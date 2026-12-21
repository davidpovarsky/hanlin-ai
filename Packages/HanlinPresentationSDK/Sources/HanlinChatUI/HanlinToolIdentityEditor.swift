import CoreTransferable
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct ImportedToolImage: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            guard let data = try await HanlinIconThumbnailLoader.importedFile(file.file) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return Self(png: data)
        }
    }
}

/// Unified Scripting-inspired icon & color customizer for user-configurable tools,
/// MCP servers, skills, agents, and MiniApps. Changes stay local and are observed
/// automatically by `HanlinToolIdentityIcon` and `HanlinToolIdentityOverride`.
public struct HanlinToolIdentityEditor: View {
    private let key: String
    private let symbol: String
    private let icons: HanlinToolIconSet?
    private let bundle: Bundle
    private let onSymbolChange: ((String) -> Void)?
    private let inlineMode: Bool

    @AppStorage private var stored: Data?
    @Environment(\.self) private var environment
    @State private var showsPickerSheet = false
    @State private var searchOrCustomInput = ""
    @State private var photo: PhotosPickerItem?
    @State private var choosingFile = false
    @State private var showsURLPrompt = false
    @State private var urlInput = ""
    @State private var failed = false
    @State private var pending: UUID?

    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 6)
    private let symbolColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)

    public init(
        key: String,
        symbol: String,
        icons: HanlinToolIconSet? = nil,
        bundle: Bundle = .main,
        inlineMode: Bool = false,
        onSymbolChange: ((String) -> Void)? = nil
    ) {
        self.key = key
        self.symbol = symbol
        self.icons = icons
        self.bundle = bundle
        self.inlineMode = inlineMode
        self.onSymbolChange = onSymbolChange
        _stored = AppStorage(HanlinIconPreferences.storageKey(key))
    }

    public init(
        capability: HanlinComposerCapabilityDescriptor,
        bundle: Bundle = .main,
        inlineMode: Bool = false,
        onSymbolChange: ((String) -> Void)? = nil
    ) {
        self.init(
            key: capability.toolIdentityKey,
            symbol: capability.systemImage,
            icons: capability.presentationIcons,
            bundle: bundle,
            inlineMode: inlineMode,
            onSymbolChange: onSymbolChange
        )
    }

    private var preferences: HanlinIconPreferences { .read(stored) }
    private var style: HanlinIconStyle { preferences.common ?? .init() }

    private var selectedGlyph: String {
        if case .symbol(let name) = style.source { return name }
        let declared = HanlinToolIdentityKey.displaySymbol(for: key, declared: symbol)
        return HanlinIconCatalog.isValidSymbol(declared) ? declared : "sparkles"
    }

    private var activeTintColor: Color {
        if let rgb = style.background ?? style.foreground {
            return Color(iconRGB: rgb)
        }
        return HanlinBadgePalette.semantic(key: key, symbol: selectedGlyph).swatchColor
    }

    private var activeRGB: UInt32? {
        style.background ?? style.foreground
    }

    private var normalizedQuery: String {
        searchOrCustomInput.trimmingCharacters(in: .whitespacesAndNewlines)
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

    nonisolated private func copy(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "ToolIdentity", bundle: HanlinLocalization.bundle)
    }

    public var body: some View {
        Group {
            if inlineMode {
                editorContent
            } else {
                Button {
                    showsPickerSheet = true
                } label: {
                    HStack(spacing: 12) {
                        HanlinToolIdentityIcon(key: key, symbol: symbol, icons: icons, size: 32, bundle: bundle)
                        Text(copy("Icon"))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showsPickerSheet) {
                    NavigationStack {
                        ScrollView {
                            editorContent
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                        }
                        .background(Color(.systemGroupedBackground))
                        .navigationTitle(copy("Icon"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button {
                                    showsPickerSheet = false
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
                    .presentationDetents([.large])
                }
            }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result {
                load { try await HanlinIconThumbnailLoader.importedFile(url) }
            }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            load { try await item.loadTransferable(type: ImportedToolImage.self)?.png }
            photo = nil
        }
        .alert("HTTPS", isPresented: $showsURLPrompt) {
            TextField("https://", text: $urlInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(copy("Apply")) { applyHTTPS() }
            Button(String(localized: "Cancel", bundle: HanlinLocalization.bundle), role: .cancel) {}
        }
        .onDisappear { pending = nil }
        .onChange(of: key) { _, _ in resetTransientState() }
    }

    private var editorContent: some View {
        VStack(spacing: 16) {
            // 1. Centered Large Live Preview
            VStack(spacing: 10) {
                HanlinToolIdentityIcon(key: key, symbol: symbol, icons: icons, size: 64, bundle: bundle)
                    .animation(.spring(response: 0.28, dampingFraction: 0.78), value: stored)
                if pending != nil {
                    ProgressView().controlSize(.small)
                }
                if failed {
                    Text(copy("Choose a valid symbol or image."))
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            // 2. Color Swatches Grid + Native ColorPicker (Scripting-style)
            LazyVGrid(columns: colorColumns, spacing: 14) {
                ForEach(HanlinBadgePalette.allCases) { palette in
                    let isChosen = activeRGB == palette.swatchRGB
                    Button {
                        applyRGB(palette.swatchRGB)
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

                ColorPicker("", selection: colorBinding, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 44, height: 44)
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            // 3. Search / Custom SF Symbol + Categorized Symbol Grid
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(
                        String(localized: "Search or enter SF Symbol name", bundle: HanlinLocalization.bundle),
                        text: $searchOrCustomInput
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        if let candidate = customSymbolCandidate {
                            select(.symbol(candidate))
                        }
                    }
                    .accessibilityIdentifier("hanlin-icon-source")

                    if !searchOrCustomInput.isEmpty {
                        Button {
                            searchOrCustomInput = ""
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
                        select(.symbol(candidate))
                    } label: {
                        HStack(spacing: 12) {
                            HanlinLivelyIconBadge(symbol: candidate, tintColor: activeTintColor, size: 36)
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
                            ForEach(category.symbols, id: \.self) { name in
                                if HanlinIconCatalog.isValidSymbol(name) {
                                    let isSelected = selectedGlyph == name
                                    Button {
                                        select(.symbol(name))
                                    } label: {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(isSelected ? activeTintColor.opacity(0.16) : Color.clear)
                                            Image(systemName: name)
                                                .font(.system(size: 20, weight: .medium))
                                                .symbolRenderingMode(.hierarchical)
                                                .foregroundStyle(isSelected ? activeTintColor : Color.secondary)
                                        }
                                        .frame(width: 44, height: 44)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(isSelected ? activeTintColor : Color.clear, lineWidth: 1.5)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    .accessibilityIdentifier("hanlin-icon-symbol-" + name)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            // 4. Custom Image Import & Reset (Clean Compact Card)
            HStack(spacing: 10) {
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(copy("Photos"), systemImage: "photo.fill")
                        .font(HanlinTypography.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(HanlinBadgePalette.oceanBlue.accentColor)

                Button { choosingFile = true } label: {
                    Label(copy("File"), systemImage: "folder.fill")
                        .font(HanlinTypography.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(HanlinBadgePalette.oceanBlue.accentColor)

                Button {
                    urlInput = ""
                    showsURLPrompt = true
                } label: {
                    Label("URL", systemImage: "link")
                        .font(HanlinTypography.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(HanlinBadgePalette.oceanBlue.accentColor)
            }

            if stored != nil {
                Button(role: .destructive) {
                    resetTransientState()
                    save(nil)
                } label: {
                    Label(copy("Restore default"), systemImage: "arrow.counterclockwise")
                        .font(HanlinTypography.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("hanlin-icon-reset")
            }
        }
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { activeTintColor },
            set: { color in
                let resolved = color.resolve(in: environment)
                func byte(_ component: Float) -> UInt32 {
                    UInt32((min(1, max(0, component)) * 255).rounded())
                }
                let rgb = byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
                applyRGB(rgb)
            }
        )
    }

    private func localizedCategoryTitle(_ category: HanlinIconCategory) -> String {
        String(localized: String.LocalizationValue(category.localizationKey), bundle: HanlinLocalization.bundle)
    }

    private func applyRGB(_ rgb: UInt32) {
        change {
            $0.background = rgb
            $0.foreground = rgb
            $0.multicolor = false
        }
    }

    private func applyHTTPS() {
        let trimmed = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = HanlinToolIcon.safeURL(trimmed) else {
            failed = true
            return
        }
        load(source: .https(url.absoluteString)) { try await HanlinIconThumbnailLoader.png(from: url) }
    }

    private func resetTransientState() {
        pending = nil
        searchOrCustomInput = ""
        failed = false
    }

    private func load(
        source: HanlinIconStyle.Source? = nil,
        _ operation: @escaping @Sendable () async throws -> Data?
    ) {
        let request = UUID()
        pending = request
        failed = false
        Task {
            let bytes = try? await operation()
            guard pending == request else { return }
            pending = nil
            guard let bytes else { failed = true; return }
            select(source ?? .imported(bytes))
        }
    }

    private func select(_ source: HanlinIconStyle.Source) {
        failed = false
        change { $0.source = source }
        if case .symbol(let name) = source { onSymbolChange?(name) }
    }

    private func change(_ update: (inout HanlinIconStyle) -> Void) {
        var value = style
        update(&value)
        save(value)
    }

    private func save(_ value: HanlinIconStyle?) {
        let next = HanlinIconPreferences(common: value)
        stored = next == .init() ? nil : try? JSONEncoder().encode(next)
    }
}
