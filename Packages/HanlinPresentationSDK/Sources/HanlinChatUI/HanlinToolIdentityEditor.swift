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

/// Embeds in the host's existing settings form. Changes stay local and are
/// observed by the same key in the picker, attached chips and activity views.
public struct HanlinToolIdentityEditor: View {
    private enum Theme: CaseIterable { case both, light, dark }
    private enum Entry: CaseIterable { case symbol, asset, https }

    private let key: String
    private let symbol: String
    private let icons: HanlinToolIconSet?
    private let bundle: Bundle
    private let onSymbolChange: ((String) -> Void)?
    @AppStorage private var stored: Data?
    @Environment(\.self) private var environment
    @State private var theme = Theme.both
    @State private var entry = Entry.symbol
    @State private var input = ""
    @State private var photo: PhotosPickerItem?
    @State private var choosingFile = false
    @State private var failed = false
    @State private var pending: UUID?

    public init(key: String, symbol: String, icons: HanlinToolIconSet? = nil,
                bundle: Bundle = .main, onSymbolChange: ((String) -> Void)? = nil) {
        self.key = key
        self.symbol = symbol
        self.icons = icons
        self.bundle = bundle
        self.onSymbolChange = onSymbolChange
        _stored = AppStorage(HanlinIconPreferences.storageKey(key))
    }

    public init(capability: HanlinComposerCapabilityDescriptor, bundle: Bundle = .main,
                onSymbolChange: ((String) -> Void)? = nil) {
        self.init(key: capability.toolIdentityKey, symbol: capability.systemImage,
                  icons: capability.presentationIcons, bundle: bundle, onSymbolChange: onSymbolChange)
    }

    private var preferences: HanlinIconPreferences { .read(stored) }
    private var scheme: ColorScheme {
        switch theme {
        case .both: environment.colorScheme
        case .light: .light
        case .dark: .dark
        }
    }
    private var style: HanlinIconStyle {
        let selected = theme == .both ? preferences.common : preferences.style(scheme)
        return selected ?? .init()
    }

    private var selectedGlyph: String {
        if case .symbol(let name) = style.source { return name }
        return HanlinToolIdentityKey.displaySymbol(for: key, declared: symbol)
    }

    nonisolated private func copy(_ key: String.LocalizationValue) -> String {
        String(localized: key, table: "ToolIdentity", bundle: HanlinLocalization.bundle)
    }

    public var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                Picker(copy("Appearance"), selection: $theme) {
                    Text(copy("Both")).tag(Theme.both)
                    Text(copy("Light")).tag(Theme.light)
                    Text(copy("Dark")).tag(Theme.dark)
                }
                .pickerStyle(.segmented)
                .onChange(of: theme) { _, _ in resetInput() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(Set([symbol] + Self.symbols)).sorted(), id: \.self) { name in
                            if HanlinIconStyle.validSymbol(name) {
                                Button { select(.symbol(name)) } label: {
                                    HanlinIdentitySymbol(key: key, glyph: name, style: style, scheme: scheme)
                                        .frame(width: HanlinControlMetrics.minimumHitTarget,
                                               height: HanlinControlMetrics.minimumHitTarget)
                                        .background(style.background.map(Color.init(iconRGB:)) ?? .clear,
                                                    in: RoundedRectangle(cornerRadius: 9))
                                        .contentShape(Rectangle())
                                        .environment(\.colorScheme, scheme)
                                }
                                .accessibilityAddTraits(style.source == .symbol(name) ? .isSelected : [])
                                .accessibilityIdentifier("hanlin-icon-symbol-" + name)
                            }
                        }
                    }
                }
                HStack {
                    Picker(copy("Source"), selection: $entry) {
                        Text(copy("Symbol")).tag(Entry.symbol)
                        Text(copy("Asset")).tag(Entry.asset)
                        Text("HTTPS").tag(Entry.https)
                    }
                    .pickerStyle(.menu)
                    .onChange(of: entry) { _, _ in resetInput() }
                    TextField(placeholder, text: $input)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        #if canImport(UIKit)
                        .textInputAutocapitalization(.never)
                        #endif
                        .onSubmit(applyEntry)
                        .accessibilityIdentifier("hanlin-icon-source")
                    Button(action: applyEntry) {
                        Image(systemName: "checkmark")
                            .frame(width: HanlinControlMetrics.minimumHitTarget,
                                   height: HanlinControlMetrics.minimumHitTarget)
                            .contentShape(Rectangle())
                    }
                        .disabled(input.isEmpty)
                        .accessibilityLabel(copy("Apply"))
                }
                HStack {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(copy("Photos"), systemImage: "photo")
                    }
                    Button { choosingFile = true } label: { Label(copy("File"), systemImage: "folder") }
                    if pending != nil { ProgressView().controlSize(.small) }
                }
                ColorPicker(copy("Symbol color"), selection: color(\.foreground, default: HanlinIconStyle.tint(key: key, symbol: selectedGlyph)), supportsOpacity: false)
                Toggle(copy("Multicolor"), isOn: Binding(get: { style.multicolor }, set: { value in
                    change { $0.multicolor = value }
                }))
                Toggle(copy("Background"), isOn: Binding(get: { style.background != nil }, set: { enabled in
                    change { $0.background = enabled ? 0xE3EFF8 : nil }
                }))
                if style.background != nil {
                    ColorPicker(copy("Background color"), selection: color(\.background, default: .clear), supportsOpacity: false)
                }
                if failed {
                    Text(copy("Choose a valid symbol or image.")).font(.caption).foregroundStyle(.secondary)
                }
                Button(copy("Restore default")) {
                    resetInput()
                    save(nil)
                }
                .accessibilityIdentifier("hanlin-icon-reset")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .padding(.vertical, 6)
        } label: {
            HStack {
                HanlinToolIdentityIcon(key: key, symbol: symbol, icons: icons, size: 26, bundle: bundle)
                    .environment(\.colorScheme, scheme)
                Text(copy("Icon"))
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
        .onDisappear { pending = nil }
        .onChange(of: key) { _, _ in resetInput() }
    }

    private static let symbols = ["sparkles", "hammer.fill", "wrench.and.screwdriver", "globe",
        "book.closed.fill", "person.crop.circle", "calendar", "cloud.sun.fill", "doc.text",
        "terminal", "map.fill", "server.rack", "puzzlepiece.extension.fill", "photo", "heart.fill"]

    private var placeholder: String {
        switch entry {
        case .symbol: "SF Symbol"
        case .asset: copy("Asset name")
        case .https: "https://"
        }
    }

    private func resetInput() {
        pending = nil
        input = ""
        failed = false
    }

    private func applyEntry() {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        switch entry {
        case .symbol where HanlinIconStyle.validSymbol(name): select(.symbol(name))
        case .asset where HanlinToolIdentityIcon.asset(name, bundle: bundle) != nil: select(.asset(name))
        case .https:
            guard let url = HanlinToolIcon.safeURL(name) else { failed = true; return }
            // Only a deliberate confirmation starts a request. A broken URL
            // leaves the previous selection intact.
            load(source: .https(url.absoluteString)) { try await HanlinIconThumbnailLoader.png(from: url) }
        default: failed = true
        }
    }

    private func load(source: HanlinIconStyle.Source? = nil,
                      _ operation: @escaping @Sendable () async throws -> Data?) {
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
        resetInput()
        change { $0.source = source }
        if case .symbol(let name) = source, theme == .both { onSymbolChange?(name) }
    }

    private func color(_ path: WritableKeyPath<HanlinIconStyle, UInt32?>, default fallback: Color) -> Binding<Color> {
        Binding(get: { style[keyPath: path].map(Color.init(iconRGB:)) ?? fallback }, set: { color in
            let value = color.resolve(in: environment)
            func byte(_ component: Float) -> UInt32 {
                UInt32((min(1, max(0, component)) * 255).rounded())
            }
            change {
                $0[keyPath: path] = byte(value.red) << 16 | byte(value.green) << 8 | byte(value.blue)
                if path == \.foreground { $0.multicolor = false }
            }
        })
    }

    private func change(_ update: (inout HanlinIconStyle) -> Void) {
        var value = style
        update(&value)
        save(value)
    }

    private func save(_ value: HanlinIconStyle?) {
        var next = preferences
        switch theme {
        case .both: next = .init(common: value)
        case .light: next.light = value
        case .dark: next.dark = value
        }
        stored = next == .init() ? nil : try? JSONEncoder().encode(next)
    }
}
