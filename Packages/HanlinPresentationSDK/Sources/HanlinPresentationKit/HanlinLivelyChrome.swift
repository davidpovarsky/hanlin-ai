#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Unified Hanlin Ocean Blue Palette

/// Unified Hanlin Ocean Blue & vibrant semantic palette for lively squircle
/// icon badges across Settings, Library, Editors, Packages, MCP, and Action Center.
public enum HanlinBadgePalette: String, CaseIterable, Identifiable, Sendable {
    case oceanBlue
    case cobalt
    case azureSky
    case sapphire
    case teal
    case royalPurple
    case emerald
    case amber
    case coral
    case rose
    case slate
    case midnight

    public var id: String { rawValue }

    public var topColor: Color {
        switch self {
        case .oceanBlue: Color(.systemBlue)
        case .cobalt: Color(red: 0.16, green: 0.44, blue: 0.92)
        case .azureSky: Color(.systemCyan)
        case .sapphire: Color(.systemIndigo)
        case .teal: Color(.systemTeal)
        case .royalPurple: Color(.systemPurple)
        case .emerald: Color(.systemGreen)
        case .amber: Color(.systemOrange)
        case .coral: Color(.systemRed)
        case .rose: Color(.systemPink)
        case .slate: Color(.systemGray)
        case .midnight: Color(red: 0.17, green: 0.19, blue: 0.23)
        }
    }

    public var bottomColor: Color { topColor }

    public var accentColor: Color { topColor }

    /// Canonical 24-bit RGB value for swatch storage and identity styling.
    public var swatchRGB: UInt32 {
        switch self {
        case .oceanBlue: 0x0A7EE6
        case .cobalt: 0x2662EB
        case .azureSky: 0x109EE8
        case .sapphire: 0x4E4AE6
        case .teal: 0x14A6B8
        case .royalPurple: 0x8B3FE6
        case .emerald: 0x1EB86A
        case .amber: 0xF59614
        case .coral: 0xE8443A
        case .rose: 0xE03070
        case .slate: 0x5B6E87
        case .midnight: 0x252B36
        }
    }

    public var swatchColor: Color {
        Color(
            .sRGB,
            red: Double((swatchRGB >> 16) & 0xFF) / 255.0,
            green: Double((swatchRGB >> 8) & 0xFF) / 255.0,
            blue: Double(swatchRGB & 0xFF) / 255.0
        )
    }

    public static func from(colorName: String?) -> HanlinBadgePalette {
        switch colorName?.lowercased() {
        case "hlred", "red": .coral
        case "hlpink", "pink": .rose
        case "hlorange", "orange", "hlautumn", "hlbrown": .amber
        case "hlyellow", "yellow": .amber
        case "hlgreen", "green", "hlspring": .emerald
        case "hlteal", "teal", "hlcyanite": .teal
        case "hlazure", "azure": .azureSky
        case "hlindigo", "indigo": .sapphire
        case "hlpurple", "purple", "hlplum": .royalPurple
        case "hlnavy", "navy": .cobalt
        case "hlgray", "gray": .slate
        default: .oceanBlue
        }
    }

    /// Semantic palette resolved from a tool/server/agent identity key and SF Symbol.
    public static func semantic(key: String, symbol: String) -> HanlinBadgePalette {
        let tokens = Set((key + " " + symbol).lowercased().split { !$0.isLetter })
        if !tokens.isDisjoint(with: ["calendar", "calendars", "event", "reminder", "reminders"]) { return .coral }
        if !tokens.isDisjoint(with: ["memory", "memories", "brain", "skill", "sparkles", "magic"]) { return .royalPurple }
        if !tokens.isDisjoint(with: ["terminal", "shell", "code", "coding", "command"]) { return .midnight }
        if !tokens.isDisjoint(with: ["python", "node", "npm", "map", "maps", "location", "mappin", "leaf"]) { return .emerald }
        if !tokens.isDisjoint(with: ["weather", "sun", "alarm", "bell", "key", "secret", "lock", "brave", "cloud"]) { return .amber }
        if !tokens.isDisjoint(with: ["search", "research", "magnifyingglass", "globe", "safari", "web", "browser"]) { return .azureSky }
        if !tokens.isDisjoint(with: ["heart", "health", "fitness", "rose"]) { return .rose }
        if !tokens.isDisjoint(with: ["server", "network", "mcp", "puzzlepiece", "book", "sefaria", "translate"]) { return .teal }
        if !tokens.isDisjoint(with: ["agent", "person", "contacts", "waveform", "audio", "speech", "voice"]) { return .sapphire }
        if !tokens.isDisjoint(with: ["canvas", "pencil", "doc", "knowledge", "note", "library"]) { return .cobalt }
        switch key.prefix(while: { $0 != ":" }) {
        case "agent": return .sapphire
        case "skill": return .royalPurple
        case "mcp": return .teal
        case "miniApp": return .azureSky
        default: return .oceanBlue
        }
    }
}

// MARK: - Lively Squircle Icon Badge

/// Clean, crisp Apple iOS Settings / Scripting-style flat squircle icon badge.
/// Zero glossy highlights, zero drop shadows, zero borders — sharp system colors
/// with balanced proportions (`28pt` default, `cornerRadius = size * 0.25`).
public struct HanlinLivelyIconBadge: View {
    private let symbol: String
    private let fillColor: Color
    private let size: CGFloat
    private let isDimmed: Bool

    public init(
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue,
        size: CGFloat = 28,
        isDimmed: Bool = false
    ) {
        self.symbol = symbol
        self.fillColor = palette.topColor
        self.size = size
        self.isDimmed = isDimmed
    }

    public init(
        symbol: String,
        topColor: Color,
        bottomColor: Color,
        size: CGFloat = 28,
        isDimmed: Bool = false
    ) {
        self.symbol = symbol
        self.fillColor = topColor
        self.size = size
        self.isDimmed = isDimmed
    }

    public init(
        symbol: String,
        tintColor: Color,
        size: CGFloat = 28,
        isDimmed: Bool = false
    ) {
        self.symbol = symbol
        self.fillColor = tintColor
        self.size = size
        self.isDimmed = isDimmed
    }

    public var body: some View {
        let radius = size * 0.25
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isDimmed ? Color(.systemGray3) : fillColor)

            Image(systemName: symbol)
                .font(.system(size: size * 0.50, weight: .medium))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Settings Hero Header

/// Consistent hero card used at the top of system tool settings, MCP details,
/// general settings, and package screens.
public struct HanlinSettingsHeroHeader<Badge: View>: View {
    private let title: String
    private let subtitle: String?
    private let badge: Badge

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder badge: () -> Badge
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 14) {
            badge

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(HanlinTypography.headline)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}

public extension HanlinSettingsHeroHeader where Badge == HanlinLivelyIconBadge {
    init(
        title: String,
        subtitle: String? = nil,
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue,
        badgeSize: CGFloat = 48
    ) {
        self.init(title: title, subtitle: subtitle) {
            HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: badgeSize)
        }
    }
}

// MARK: - Unified Settings Row Label & Tag Chip

/// Shared list row label pairing a 30pt lively icon badge with primary and optional secondary text.
public struct HanlinSettingsRowLabel: View {
    private let title: String
    private let subtitle: String?
    private let symbol: String
    private let palette: HanlinBadgePalette
    private let badgeSize: CGFloat
    private let isDimmed: Bool

    public init(
        title: String,
        subtitle: String? = nil,
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue,
        badgeSize: CGFloat = 28,
        isDimmed: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.palette = palette
        self.badgeSize = badgeSize
        self.isDimmed = isDimmed
    }

    public var body: some View {
        HStack(spacing: 12) {
            HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: badgeSize, isDimmed: isDimmed)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(HanlinTypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
    }
}

/// Compact pill chip for environment tags, mode badges, and capability markers.
public struct HanlinTagChip: View {
    private let text: String
    private let tint: Color
    private let symbol: String?
    private let isSelected: Bool

    public init(
        _ text: String,
        symbol: String? = nil,
        tint: Color = HanlinBadgePalette.oceanBlue.accentColor,
        isSelected: Bool = false
    ) {
        self.text = text
        self.symbol = symbol
        self.tint = tint
        self.isSelected = isSelected
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(HanlinTypography.caption2.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(isSelected ? Color.white : tint)
        .background(
            isSelected ? tint : tint.opacity(0.12),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(tint.opacity(isSelected ? 0 : 0.22), lineWidth: 0.75)
        )
    }
}

// MARK: - Unified Lively Empty State

/// Shared empty state view built on `ContentUnavailableView` with a lively squircle badge.
public struct HanlinEmptyStateView<Actions: View>: View {
    private let title: String
    private let description: String?
    private let symbol: String
    private let palette: HanlinBadgePalette
    private let actions: Actions

    public init(
        title: String,
        description: String? = nil,
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.description = description
        self.symbol = symbol
        self.palette = palette
        self.actions = actions()
    }

    public var body: some View {
        ContentUnavailableView {
            VStack(spacing: 14) {
                HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 54)
                Text(title)
            }
        } description: {
            if let description, !description.isEmpty {
                Text(description)
            }
        } actions: {
            actions
        }
    }
}

public extension HanlinEmptyStateView where Actions == EmptyView {
    init(
        title: String,
        description: String? = nil,
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue
    ) {
        self.init(title: title, description: description, symbol: symbol, palette: palette) {
            EmptyView()
        }
    }
}

// MARK: - Categorized SF Symbol Catalog (for Unified Icon Picker)

public struct HanlinIconCategory: Identifiable, Sendable {
    public let id: String
    public let localizationKey: String
    public let symbols: [String]

    public init(id: String, localizationKey: String, symbols: [String]) {
        self.id = id
        self.localizationKey = localizationKey
        self.symbols = symbols
    }
}

public enum HanlinIconCatalog {
    public static let categories: [HanlinIconCategory] = [
        HanlinIconCategory(
            id: "general",
            localizationKey: "General",
            symbols: [
                "sparkles", "star.fill", "bolt.fill", "bookmark.fill",
                "heart.fill", "flag.fill", "tag.fill", "bell.fill",
                "flame.fill", "lightbulb.fill", "crown.fill", "gift.fill"
            ]
        ),
        HanlinIconCategory(
            id: "development",
            localizationKey: "Tools & Servers",
            symbols: [
                "terminal.fill", "chevron.left.forwardslash.chevron.right", "server.rack", "cpu.fill",
                "puzzlepiece.extension.fill", "network", "wrench.and.screwdriver.fill", "hammer.fill",
                "gearshape.fill", "shippingbox.fill", "lock.shield.fill", "key.fill"
            ]
        ),
        HanlinIconCategory(
            id: "documents",
            localizationKey: "Knowledge & Docs",
            symbols: [
                "doc.text.fill", "books.vertical.fill", "book.closed.fill", "folder.fill",
                "tray.full.fill", "archivebox.fill", "note.text", "list.bullet.rectangle.portrait.fill",
                "paperclip", "link", "magnifyingglass", "character.book.closed.fill"
            ]
        ),
        HanlinIconCategory(
            id: "communication",
            localizationKey: "Communication",
            symbols: [
                "bubble.left.and.bubble.right.fill", "paperplane.fill", "envelope.fill", "person.fill",
                "person.2.fill", "brain.head.profile.fill", "wand.and.stars", "waveform",
                "mic.fill", "globe", "megaphone.fill", "hand.raised.fill"
            ]
        ),
        HanlinIconCategory(
            id: "media",
            localizationKey: "Media & Design",
            symbols: [
                "photo.fill", "camera.fill", "paintbrush.fill", "pencil.and.outline",
                "music.note", "film.fill", "play.rectangle.fill", "sparkles.rectangle.stack.fill",
                "square.grid.2x2.fill", "cube.fill", "paintpalette.fill", "eye.fill"
            ]
        ),
        HanlinIconCategory(
            id: "weather",
            localizationKey: "Weather & Nature",
            symbols: [
                "sun.max.fill", "cloud.sun.fill", "cloud.rain.fill", "snowflake",
                "wind", "leaf.fill", "drop.fill", "moon.stars.fill",
                "thermometer.medium", "tornado", "bolt.cloud.fill", "sunrise.fill"
            ]
        ),
        HanlinIconCategory(
            id: "travel",
            localizationKey: "Maps & Travel",
            symbols: [
                "map.fill", "location.fill", "mappin.and.ellipse", "compass.drawing",
                "car.fill", "bus.fill", "tram.fill", "airplane",
                "bicycle", "figure.walk", "ferry.fill", "fuelpump.fill"
            ]
        ),
        HanlinIconCategory(
            id: "devices",
            localizationKey: "Devices & Time",
            symbols: [
                "iphone", "ipad", "laptopcomputer", "desktopcomputer",
                "applewatch", "tv.fill", "printer.fill", "headphones",
                "keyboard.fill", "calendar", "clock.fill", "alarm.fill"
            ]
        )
    ]

    public static func isValidSymbol(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 140 else { return false }
        #if canImport(UIKit)
        return UIImage(systemName: name) != nil
        #elseif canImport(AppKit)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #else
        return true
        #endif
    }
}

// MARK: - Readable iPad Settings Layout & Model Name Cleaner

/// Uses Apple's native insetGrouped margins on both iPhone and iPad so section
/// cards align cleanly with navigation titles and section headers (matching native Settings / Scripting).
private struct HanlinReadableSettingsLayoutModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
    }
}

public extension View {
    func hanlinReadableSettingsLayout() -> some View {
        modifier(HanlinReadableSettingsLayoutModifier())
    }
}

/// Cleans internal deduplication prefixes like `repeat_<UUID>_` from user-facing
/// model names so settings rows remain readable.
public enum HanlinModelNameFormatter {
    public static func cleanedDisplayName(_ raw: String?) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let pattern = #"^repeat_[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}_"#
        let stripped = trimmed.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        return stripped.isEmpty ? trimmed : stripped
    }
}
#endif
