import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinLocalization
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// User artwork belongs to this installation, never to a model request, tool
/// manifest or message. The stored image is the bounded thumbnail, not the photo.
struct HanlinIconStyle: Codable, Equatable, Sendable {
    enum Source: Codable, Equatable, Sendable {
        case symbol(String), asset(String), https(String), imported(Data)
    }
    var source: Source?
    var foreground: UInt32?
    var background: UInt32?
    var multicolor = true

    static func validSymbol(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 140 else { return false }
        #if canImport(UIKit)
        return UIImage(systemName: name) != nil
        #else
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #endif
    }

    static func tint(key: String, symbol: String) -> Color {
        // A server name and the registry namespace are not the tool's purpose.
        let identity = key.split(separator: ":", maxSplits: 1).last ?? key[...]
        let name = HanlinToolIdentityKey.serverFallback(for: key) == nil
            ? identity : identity.split(separator: "/", maxSplits: 1).last ?? identity
        let tokens = Set((String(name) + " " + symbol).lowercased().split { !$0.isLetter })
        if !tokens.isDisjoint(with: ["calendar", "calendars", "event"]) { return .red }
        if !tokens.isDisjoint(with: ["memory", "memories", "brain"]) { return .purple }
        if !tokens.isDisjoint(with: ["code", "coding", "terminal", "python", "forwardslash"]) { return .green }
        if !tokens.isDisjoint(with: ["contacts", "contact"]) { return .indigo }
        if !tokens.isDisjoint(with: ["weather", "sun", "alarm", "alarms", "bell", "notifications"]) { return .orange }
        if !tokens.isDisjoint(with: ["search", "research", "magnifyingglass"]) { return .cyan }
        if !tokens.isDisjoint(with: ["person", "audio", "speech", "waveform"]) { return .indigo }
        if !tokens.isDisjoint(with: ["photos", "photo", "camera", "media", "film", "sparkles"]) { return .purple }
        if !tokens.isDisjoint(with: ["heart", "health", "pdf"]) { return .pink }
        if !tokens.isDisjoint(with: ["map", "maps", "location", "mappin", "leaf", "safari", "globe"]) { return .green }
        if !tokens.isDisjoint(with: ["server", "network", "book", "sefaria"]) { return .teal }
        if !tokens.isDisjoint(with: ["calculator", "calculate"]) { return .cyan }
        switch key.prefix(while: { $0 != ":" }) {
        case "agent": return .indigo
        case "skill": return .purple
        case "mcp": return .teal
        case "miniApp": return .cyan
        default: return .blue
        }
    }
}

struct HanlinIconPreferences: Codable, Equatable, Sendable {
    var common: HanlinIconStyle?
    var light: HanlinIconStyle?
    var dark: HanlinIconStyle?

    static func storageKey(_ key: String) -> String {
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return "hanlin.tool.appearance.v1." + digest
    }

    static func read(_ data: Data?) -> Self {
        guard let data, data.count <= 524_288 else { return Self() }
        return (try? JSONDecoder().decode(Self.self, from: data)) ?? Self()
    }

    func style(_ scheme: ColorScheme) -> HanlinIconStyle? {
        (scheme == .dark ? dark : light) ?? common
    }
}

extension Color {
    init(iconRGB rgb: UInt32) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

extension HanlinComposerCapabilityDescriptor {
    public var toolIdentityKey: String {
        presentationIconKey ?? HanlinToolIdentityKey.capability(reference)
    }
}

/// One rendering path for all shells. A missing or malformed override falls
/// through to the declared artwork, then the original SF Symbol.
public struct HanlinToolIdentityIcon: View {
    private let key: String
    private let symbol: String
    private let icons: HanlinToolIconSet?
    private let size: CGFloat
    private let bundle: Bundle
    private let fallback: AnyView?
    private let previewPreferences: HanlinIconPreferences?
    @Environment(\.colorScheme) private var scheme
    @AppStorage private var stored: Data?
    @AppStorage private var server: Data?
    @State private var loaded: Loaded?

    private struct Request: Equatable {
        let style: HanlinIconStyle?
        let icons: HanlinToolIconSet?
        let scheme: ColorScheme
        let bundleURL: URL
    }
    private struct Loaded {
        let request: Request
        let image: Image?
    }

    public init(key: String, symbol: String, icons: HanlinToolIconSet? = nil,
                size: CGFloat = 22, bundle: Bundle = .main) {
        self.init(key: key, symbol: symbol, icons: icons, size: size, bundle: bundle, fallback: nil)
    }

    fileprivate init(key: String, symbol: String, icons: HanlinToolIconSet?,
                     size: CGFloat, bundle: Bundle, fallback: AnyView?,
                     previewPreferences: HanlinIconPreferences? = nil) {
        self.key = key
        self.symbol = symbol
        self.icons = icons
        self.size = size
        self.bundle = bundle
        self.fallback = fallback
        self.previewPreferences = previewPreferences
        _stored = AppStorage(HanlinIconPreferences.storageKey(key))
        _server = AppStorage(HanlinIconPreferences.storageKey(HanlinToolIdentityKey.serverFallback(for: key) ?? key))
    }

    public init(capability: HanlinComposerCapabilityDescriptor, size: CGFloat = 22, bundle: Bundle = .main) {
        self.init(key: capability.toolIdentityKey, symbol: capability.systemImage,
                  icons: capability.presentationIcons, size: size, bundle: bundle)
    }

    init(previewKey: String, symbol: String, icons: HanlinToolIconSet?,
         size: CGFloat, bundle: Bundle, preferences: HanlinIconPreferences) {
        self.init(key: previewKey, symbol: symbol, icons: icons, size: size,
                  bundle: bundle, fallback: nil, previewPreferences: preferences)
    }

    private var request: Request {
        let style: HanlinIconStyle?
        if let previewPreferences {
            style = previewPreferences.style(scheme)
        } else {
            style = HanlinIconPreferences.read(stored).style(scheme)
                ?? HanlinIconPreferences.read(server).style(scheme)
        }
        return Request(style: style, icons: icons, scheme: scheme, bundleURL: bundle.bundleURL)
    }

    public var body: some View {
        let current = request
        let style = current.style
        let custom = Self.symbol(style)
        let declared = HanlinToolIdentityKey.displaySymbol(for: key, declared: symbol)
        let glyph = custom ?? (HanlinIconStyle.validSymbol(declared) ? declared : "wrench.and.screwdriver")
        let background = style?.background.map(Color.init(iconRGB:))
        Group {
            if loaded?.request == current, let image = loaded?.image {
                image.renderingMode(.original).resizable().scaledToFit()
            } else if custom == nil, let fallback {
                fallback
            } else {
                HanlinIdentitySymbol(key: key, glyph: glyph, style: style, scheme: scheme)
                    .font(.system(size: size * 0.78, weight: .medium))
            }
        }
        .padding(background == nil ? 0 : size * 0.1)
        .frame(width: size, height: size)
        .background(background ?? .clear, in: RoundedRectangle(cornerRadius: size * 0.24))
        .accessibilityHidden(true)
        .task(id: current) {
            let image = await resolve(current)
            guard !Task.isCancelled else { return }
            loaded = Loaded(request: current, image: image)
        }
    }

    private static func symbol(_ style: HanlinIconStyle?) -> String? {
        guard case .symbol(let name) = style?.source, HanlinIconStyle.validSymbol(name) else { return nil }
        return name
    }

    private func resolve(_ request: Request) async -> Image? {
        switch request.style?.source {
        case .symbol where Self.symbol(request.style) != nil: return nil
        case .imported(let bytes):
            if let image = Self.image(bytes) { return image }
        case .asset(let name):
            if let image = Self.asset(name, bundle: bundle) { return image }
        case .https(let raw):
            if let url = HanlinToolIcon.safeURL(raw),
               let bytes = try? await HanlinIconThumbnailLoader.png(from: url),
               let image = Self.image(bytes) { return image }
        default: break
        }
        guard !Task.isCancelled, let icons = request.icons else { return nil }
        if let name = icons.asset {
            if let image = Self.asset(name, bundle: bundle, declaredID: icons.bundleID) { return image }
        }
        if let file = icons.packageFile, let bytes = try? await HanlinIconThumbnailLoader.importedFile(file),
           let image = Self.image(bytes) { return image }
        for url in icons.candidateURLs(for: request.scheme == .dark ? .dark : .light) {
            guard !Task.isCancelled else { return nil }
            if let bytes = try? await HanlinIconThumbnailLoader.png(from: url),
               let image = Self.image(bytes) { return image }
        }
        return nil
    }

    // SwiftPM resource bundles are not reliably discoverable by identifier.
    // Match Image(hanlinAsset:) while respecting explicitly scoped tool bundles.
    static func assetBundles(host: Bundle, declaredID: String?) -> [Bundle] {
        let shared = HanlinLocalization.bundle
        if let declaredID, declaredID != shared.bundleIdentifier {
            if declaredID == host.bundleIdentifier { return [host] }
            return Bundle(identifier: declaredID).map { [$0] } ?? []
        }
        if declaredID == nil, host != .main, host != shared { return [host] }
        return host == shared ? [shared] : [shared, host]
    }

    static func asset(_ name: String, bundle: Bundle, declaredID: String? = nil) -> Image? {
        guard let name = HanlinToolIconSet.assetName(name) else { return nil }
        for candidate in assetBundles(host: bundle, declaredID: declaredID) {
            if let image = bundledImage(name, bundle: candidate) { return image }
        }
        return nil
    }

    private static func bundledImage(_ name: String, bundle: Bundle) -> Image? {
        #if canImport(UIKit)
        return UIImage(named: name, in: bundle, compatibleWith: nil).map { Image(uiImage: $0) }
        #else
        return bundle.image(forResource: name).map { Image(nsImage: $0) }
        #endif
    }

    private static func image(_ data: Data) -> Image? {
        #if canImport(UIKit)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #else
        return NSImage(data: data).map { Image(nsImage: $0) }
        #endif
    }
}

public struct HanlinToolIdentityOverride<Content: View>: View {
    private let icon: HanlinToolIdentityIcon

    public init(key: String, size: CGFloat = 22, @ViewBuilder fallback: () -> Content) {
        icon = HanlinToolIdentityIcon(key: key, symbol: "wrench", icons: nil,
                                     size: size, bundle: .main, fallback: AnyView(fallback()))
    }

    public var body: some View { icon }
}

/// Preview the same symbol layers and colors in the editor and every consumer.
struct HanlinIdentitySymbol: View {
    let key: String
    let glyph: String
    let style: HanlinIconStyle?
    let scheme: ColorScheme

    var body: some View {
        let image = Image(systemName: glyph)
        // Apple's white multicolor cloud disappears on light surfaces.
        if glyph.hasPrefix("cloud.sun"), style?.multicolor != false {
            image.symbolRenderingMode(.palette)
                .foregroundStyle(scheme == .light ? Color.blue : Color.white, Color.orange)
        } else {
            image.symbolRenderingMode(style?.multicolor == true ? .multicolor : .monochrome)
                .foregroundStyle(style?.foreground.map(Color.init(iconRGB:))
                                 ?? HanlinIconStyle.tint(key: key, symbol: glyph))
        }
    }
}
