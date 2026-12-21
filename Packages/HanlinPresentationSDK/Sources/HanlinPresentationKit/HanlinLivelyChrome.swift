#if canImport(SwiftUI)
import SwiftUI

/// Unified Hanlin Ocean Blue & vibrant semantic palette for lively squircle
/// icon badges across Settings, Library, Editors, and Action Center.
public enum HanlinBadgePalette: String, CaseIterable, Sendable {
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

    public var topColor: Color {
        switch self {
        case .oceanBlue: Color(red: 0.12, green: 0.62, blue: 0.96)
        case .cobalt: Color(red: 0.22, green: 0.49, blue: 0.96)
        case .azureSky: Color(red: 0.16, green: 0.74, blue: 0.98)
        case .sapphire: Color(red: 0.37, green: 0.42, blue: 0.96)
        case .teal: Color(red: 0.11, green: 0.74, blue: 0.76)
        case .royalPurple: Color(red: 0.64, green: 0.36, blue: 0.94)
        case .emerald: Color(red: 0.18, green: 0.79, blue: 0.50)
        case .amber: Color(red: 0.99, green: 0.68, blue: 0.16)
        case .coral: Color(red: 0.98, green: 0.37, blue: 0.34)
        case .rose: Color(red: 0.96, green: 0.32, blue: 0.56)
        case .slate: Color(red: 0.43, green: 0.52, blue: 0.65)
        case .midnight: Color(red: 0.21, green: 0.24, blue: 0.30)
        }
    }

    public var bottomColor: Color {
        switch self {
        case .oceanBlue: Color(red: 0.04, green: 0.38, blue: 0.78)
        case .cobalt: Color(red: 0.11, green: 0.28, blue: 0.76)
        case .azureSky: Color(red: 0.03, green: 0.50, blue: 0.84)
        case .sapphire: Color(red: 0.22, green: 0.22, blue: 0.74)
        case .teal: Color(red: 0.06, green: 0.47, blue: 0.65)
        case .royalPurple: Color(red: 0.42, green: 0.17, blue: 0.76)
        case .emerald: Color(red: 0.07, green: 0.56, blue: 0.34)
        case .amber: Color(red: 0.86, green: 0.45, blue: 0.05)
        case .coral: Color(red: 0.80, green: 0.17, blue: 0.20)
        case .rose: Color(red: 0.76, green: 0.14, blue: 0.38)
        case .slate: Color(red: 0.25, green: 0.33, blue: 0.45)
        case .midnight: Color(red: 0.10, green: 0.12, blue: 0.16)
        }
    }

    public var accentColor: Color { bottomColor }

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
}

/// Lively Apple-style squircle icon badge with dual-tone rich gradient,
/// subtle top highlight, hairline inner rim, and soft colored shadow.
public struct HanlinLivelyIconBadge: View {
    private let symbol: String
    private let palette: HanlinBadgePalette
    private let size: CGFloat
    private let isDimmed: Bool

    public init(
        symbol: String,
        palette: HanlinBadgePalette = .oceanBlue,
        size: CGFloat = 30,
        isDimmed: Bool = false
    ) {
        self.symbol = symbol
        self.palette = palette
        self.size = size
        self.isDimmed = isDimmed
    }

    public var body: some View {
        let radius = size * 0.26
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDimmed
                            ? [Color.gray.opacity(0.45), Color.gray.opacity(0.65)]
                            : [palette.topColor, palette.bottomColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if !isDimmed {
                Circle()
                    .fill(.white.opacity(0.20))
                    .frame(width: size * 0.85, height: size * 0.85)
                    .offset(x: -size * 0.24, y: -size * 0.30)
            }

            Image(systemName: symbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(isDimmed ? 0.14 : 0.30), lineWidth: 0.75)
        )
        .shadow(
            color: (isDimmed ? Color.black : palette.bottomColor).opacity(isDimmed ? 0.08 : 0.26),
            radius: size * 0.11,
            y: size * 0.05
        )
        .accessibilityHidden(true)
    }
}

/// Readable horizontal margin on regular-width (iPad) settings/library lists so
/// rows never stretch edge-to-edge across wide displays.
private struct HanlinReadableSettingsLayoutModifier: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content.contentMargins(
            .horizontal,
            horizontalSizeClass == .regular ? 72 : 0,
            for: .scrollContent
        )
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
