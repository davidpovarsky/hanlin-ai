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
    private let visualPicker: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HanlinIconPreferences?
    @State private var symbolQuery = ""
    @State private var categoryIndex = 0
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
                bundle: Bundle = .main, onSymbolChange: ((String) -> Void)? = nil,
                visualPicker: Bool = false) {
        self.key = key
        self.symbol = symbol
        self.icons = icons
        self.bundle = bundle
        self.onSymbolChange = onSymbolChange
        self.visualPicker = visualPicker
        _stored = AppStorage(HanlinIconPreferences.storageKey(key))
    }

    public init(capability: HanlinComposerCapabilityDescriptor, bundle: Bundle = .main,
                onSymbolChange: ((String) -> Void)? = nil) {
        self.init(key: capability.toolIdentityKey, symbol: capability.systemImage,
                  icons: capability.presentationIcons, bundle: bundle, onSymbolChange: onSymbolChange)
    }

    private var preferences: HanlinIconPreferences { draft ?? .read(stored) }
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
        Group {
            if visualPicker { visualEditor }
            else { inlineEditor }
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
        .onChange(of: key) { _, _ in
            draft = nil
            resetInput()
        }
    }

    private var inlineEditor: some View {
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
    }

    // The MiniApps user-facing editor is a transactional visual picker.
    // Existing inline configuration consumers retain their original behavior.
    private func local(_ english: String, _ hebrew: String) -> String {
        environment.locale.language.languageCode?.identifier == "he" ? hebrew : english
    }

    private static let palettes: [(UInt32, String, String)] = [
        (0x0EBAC5, "Turquoise", "טורקיז"), (0x08A5E8, "Sky blue", "תכלת"),
        (0x007AFF, "Blue", "כחול"), (0x5754E9, "Indigo", "אינדיגו"),
        (0x8756CA, "Purple", "סגול"), (0xCC37CA, "Magenta", "מג׳נטה"),
        (0xF354A6, "Pink", "ורוד"), (0xFF3B30, "Red", "אדום"),
        (0xFF9500, "Orange", "כתום"), (0xE2BA00, "Yellow", "צהוב"),
        (0x2EAD57, "Green", "ירוק"), (0x84919C, "Gray", "אפור"),
        (0xB49D83, "Sand", "חול"), (0x222222, "Black", "שחור")
    ]

    // Public SF Symbols API validates each candidate on the installed OS.
    // A typed name also admits valid symbols outside these curated categories.
    private static let symbolGroups: [(String, String, String, [String])] = [
        ("Essentials", "כללי", "square.grid.2x2", [
            "sparkles","star","star.fill","heart","heart.fill","bolt","bolt.fill","flame","leaf","sun.max",
            "moon.stars","checkmark.circle","xmark.circle","plus.circle","minus.circle","questionmark.circle",
            "exclamationmark.triangle","flag","bookmark","tag","pin","paperclip","lock","lock.open","key",
            "shield","hand.thumbsup","gift","crown","trophy","bell","bell.fill"]),
        ("Communication", "תקשורת", "message", [
            "message","message.fill","bubble.left.and.bubble.right","envelope","envelope.fill","tray",
            "tray.and.arrow.down","paperplane","phone","phone.fill","video","person","person.crop.circle",
            "person.2","person.3","contact","at","quote.bubble","megaphone","mic","waveform"]),
        ("Time & productivity", "זמן ועבודה", "calendar", [
            "alarm","alarm.fill","clock","timer","stopwatch","hourglass","calendar","calendar.badge.plus",
            "checklist","list.bullet","list.number","rectangle.grid.1x2","square.and.pencil","pencil",
            "pencil.and.outline","note.text","doc","doc.text","doc.on.doc","folder","folder.fill",
            "archivebox","books.vertical","book","book.closed","book.closed.fill","graduationcap","calculator",
            "chart.bar","chart.line.uptrend.xyaxis","chart.pie","tablecells"]),
        ("Media", "מדיה", "photo", [
            "photo","photo.fill","photo.on.rectangle","camera","camera.fill","camera.viewfinder",
            "film","play.rectangle","play.circle","pause.circle","music.note","music.note.list",
            "headphones","speaker.wave.2","record.circle","guitars","pianokeys","paintbrush",
            "paintpalette","wand.and.stars","crop","scissors","viewfinder","qrcode","barcode"]),
        ("Devices & tools", "מכשירים וכלים", "desktopcomputer", [
            "iphone","ipad","laptopcomputer","desktopcomputer","applewatch","tv","keyboard","printer",
            "externaldrive","server.rack","cpu","memorychip","network","wifi","antenna.radiowaves.left.and.right",
            "globe","magnifyingglass","gearshape","slider.horizontal.3","wrench","hammer",
            "wrench.and.screwdriver","terminal","chevron.left.forwardslash.chevron.right","curlybraces",
            "puzzlepiece.extension.fill","shippingbox","square.and.arrow.up","square.and.arrow.down"]),
        ("Places & travel", "מקומות ונסיעות", "map", [
            "map","map.fill","mappin","location","location.fill","safari","house","house.fill","building.2",
            "storefront","cart","bag","car","bus","tram","train.side.front.car","airplane","bicycle",
            "figure.walk","road.lanes","fuelpump","suitcase","bed.double","fork.knife","cup.and.saucer"]),
        ("Nature & health", "טבע ובריאות", "cloud.sun", [
            "sun.max.fill","moon.fill","cloud","cloud.sun.fill","cloud.rain","cloud.snow","cloud.bolt",
            "wind","thermometer","drop","umbrella","snowflake","mountain.2","tree","pawprint","fish",
            "bird","heart.text.square","cross.case","cross.fill","bandage","pills","stethoscope","figure.run",
            "figure.mind.and.body","dumbbell","fork.knife.circle","water.waves"]),
        ("Games & objects", "משחקים וחפצים", "gamecontroller", [
            "gamecontroller","dice","die.face.1","die.face.5","puzzlepiece","sportscourt","soccerball",
            "basketball","tennisball","target","party.popper","balloon","theatermasks","lightbulb",
            "flashlight.on.fill","hammer.fill","scissors","ruler","paintbrush.pointed","binoculars","scope"])
    ]

    private var filteredSymbols: [String] {
        let term = symbolQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = Self.symbolGroups
        let candidates: [String]
        if !term.isEmpty {
            candidates = [symbol] + groups.flatMap { group in
                if group.0.localizedStandardContains(term) || group.1.localizedStandardContains(term) {
                    return group.3
                }
                return group.3.filter { $0.localizedStandardContains(term) }
            } + (HanlinIconStyle.validSymbol(term) ? [term] : [])
        } else if categoryIndex == 0 {
            candidates = [symbol] + groups.flatMap { $0.3 }
        } else {
            candidates = groups[categoryIndex - 1].3
        }
        var seen = Set<String>()
        return candidates.filter { seen.insert($0).inserted && HanlinIconStyle.validSymbol($0) }
            .filter { term.isEmpty || $0 != symbol || symbol.localizedStandardContains(term) || groups.contains { ($0.0.localizedStandardContains(term) || $0.1.localizedStandardContains(term)) && $0.3.contains(symbol) } }
    }

    private var visualEditor: some View {
        ScrollView {
            VStack(spacing: 22) {
                HanlinToolIdentityIcon(previewKey: key, symbol: symbol, icons: icons,
                    size: 96, bundle: bundle, preferences: .init(common: style))
                    .environment(\.colorScheme, scheme)
                    .padding(20)
                    .background(.background, in: RoundedRectangle(cornerRadius: 28))
                    .accessibilityIdentifier("hanlin-icon-preview")
                    .frame(maxWidth: .infinity)
                colorPalette
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField(local("Search symbols", "חיפוש סמלים"), text: $symbolQuery)
                            .autocorrectionDisabled()
                            #if canImport(UIKit)
                            .textInputAutocapitalization(.never)
                            #endif
                            .accessibilityIdentifier("hanlin-icon-search")
                    }
                    .padding(12)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            categoryButton(index: 0, title: local("All", "הכל"), icon: "square.grid.2x2")
                            ForEach(Self.symbolGroups.indices, id: \.self) { index in
                                let group = Self.symbolGroups[index]
                                categoryButton(index: index + 1, title: local(group.0, group.1), icon: group.2)
                            }
                        }
                    }
                    if filteredSymbols.isEmpty {
                        ContentUnavailableView.search(text: symbolQuery)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 49), spacing: 10)], spacing: 10) {
                            ForEach(filteredSymbols, id: \.self) { name in
                                Button { select(.symbol(name)) } label: {
                                    let selected = selectedGlyph == name && (style.source == nil || style.source == .symbol(name))
                                    Image(systemName: name)
                                        .font(.system(size: 22, weight: .medium))
                                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                        .frame(maxWidth: .infinity, minHeight: 50)
                                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 12)
                                                .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2)
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(name.replacingOccurrences(of: ".", with: " "))
                                .accessibilityAddTraits(style.source == .symbol(name) ? .isSelected : [])
                                .accessibilityIdentifier("hanlin-icon-symbol-" + name)
                            }
                        }
                    }
                }
                .padding(16)
                .background(.background, in: RoundedRectangle(cornerRadius: 24))

                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label(copy("Photos"), systemImage: "photo")
                        }
                        Spacer()
                        Button { choosingFile = true } label: { Label(copy("File"), systemImage: "folder") }
                        if pending != nil { ProgressView().controlSize(.small) }
                    }
                    DisclosureGroup(local("Advanced appearance", "אפשרויות מראה מתקדמות")) {
                        VStack(alignment: .leading, spacing: 14) {
                            Picker(copy("Appearance"), selection: $theme) {
                                Text(copy("Both")).tag(Theme.both)
                                Text(copy("Light")).tag(Theme.light)
                                Text(copy("Dark")).tag(Theme.dark)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: theme) { _, _ in resetInput() }
                            HStack {
                                Picker(copy("Source"), selection: $entry) {
                                    Text(copy("Symbol")).tag(Entry.symbol)
                                    Text(copy("Asset")).tag(Entry.asset)
                                    Text("HTTPS").tag(Entry.https)
                                }
                                .onChange(of: entry) { _, _ in resetInput() }
                                TextField(placeholder, text: $input)
                                    .textFieldStyle(.roundedBorder)
                                    .autocorrectionDisabled()
                                    .onSubmit(applyEntry)
                                    .accessibilityIdentifier("hanlin-icon-source")
                                Button(action: applyEntry) { Image(systemName: "checkmark") }
                                    .disabled(input.isEmpty)
                                    .accessibilityLabel(copy("Apply"))
                            }
                            Toggle(copy("Multicolor"), isOn: Binding(get: { style.multicolor }, set: { value in
                                change { $0.multicolor = value }
                            }))
                            Toggle(copy("Background"), isOn: Binding(get: { style.background != nil }, set: { enabled in
                                change { $0.background = enabled ? 0xE3EFF8 : nil }
                            }))
                            if style.background != nil {
                                ColorPicker(copy("Background color"), selection: color(\.background, default: .clear), supportsOpacity: false)
                            }
                        }
                        .padding(.top, 10)
                    }
                    if failed {
                        Text(copy("Choose a valid symbol or image."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button(copy("Restore default")) {
                        resetInput()
                        save(nil)
                    }
                    .accessibilityIdentifier("hanlin-icon-reset")
                }
                .padding(16)
                .background(.background, in: RoundedRectangle(cornerRadius: 24))
            }
            .padding(20)
        }
        #if canImport(UIKit)
        .background(Color(uiColor: .systemGroupedBackground))
        #endif
        .navigationTitle(local("Edit Icon", "עריכת אייקון"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(local("Cancel", "ביטול")) { dismiss() }
                    .accessibilityIdentifier("hanlin-icon-cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(local("Done", "סיום"), systemImage: "checkmark") {
                    if let draft {
                        stored = draft == .init() ? nil : try? JSONEncoder().encode(draft)
                        if case .symbol(let name) = draft.common?.source { onSymbolChange?(name) }
                    }
                    dismiss()
                }
                .disabled(pending != nil)
                .accessibilityIdentifier("hanlin-icon-done")
            }
        }
        .onAppear { if draft == nil { draft = .read(stored) } }
    }

    private var colorPalette: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 12)], spacing: 12) {
            ForEach(Self.palettes.indices, id: \.self) { index in
                let value = Self.palettes[index]
                Button {
                    change { $0.foreground = value.0; $0.multicolor = false }
                } label: {
                    Circle()
                        .fill(Color(iconRGB: value.0))
                        .frame(width: 35, height: 35)
                        .overlay {
                            if style.foreground == value.0 {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(3)
                        .overlay { Circle().strokeBorder(style.foreground == value.0 ? Color.primary : .clear, lineWidth: 2) }
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(local(value.1, value.2))
                .accessibilityIdentifier("hanlin-icon-color-" + String(value.0, radix: 16))
                .accessibilityAddTraits(style.foreground == value.0 ? .isSelected : [])
            }
            ColorPicker(local("Custom color", "צבע מותאם"), selection:
                color(\.foreground, default: HanlinIconStyle.tint(key: key, symbol: selectedGlyph)), supportsOpacity: false)
                .labelsHidden()
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel(local("Custom color", "צבע מותאם"))
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 24))
    }

    private func categoryButton(index: Int, title: String, icon: String) -> some View {
        Button {
            categoryIndex = index
            symbolQuery = ""
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(categoryIndex == index ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08),
                            in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(categoryIndex == index ? Color.accentColor : Color.primary)
        .accessibilityAddTraits(categoryIndex == index ? .isSelected : [])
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
        if !visualPicker, case .symbol(let name) = source, theme == .both { onSymbolChange?(name) }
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
        if visualPicker { draft = next }
        else { stored = next == .init() ? nil : try? JSONEncoder().encode(next) }
    }
}
