#if canImport(SwiftUI)
import HanlinPlatformContracts
import SwiftUI
import HanlinPresentationKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Resolved current-host style, scoped to one SwiftUI subtree. Message/profile
/// snapshots retain their own semantic versions and do not write this value.
public struct HanlinHostSurface: Sendable {
    public let resolution: HostSurfaceResolution
    public let reducesTransparency: Bool

    public init(_ descriptor: HostSurfaceDescriptor?, colorScheme: ColorScheme = .light,
                contrast: ColorSchemeContrast = .standard, reducesTransparency: Bool = false) {
        resolution = .init(descriptor, colorScheme: colorScheme == .dark ? .dark : .light,
                           increasedContrast: contrast == .increased)
        self.reducesTransparency = reducesTransparency
    }

    public static let original = Self(nil)
    public var title: String? { resolution.descriptor?.title }
    public var background: Color? { resolution.palette.background.map(Self.color) }
    public var foreground: Color? { resolution.palette.foreground.map(Self.color) }
    public var secondaryForeground: Color? { resolution.palette.secondaryForeground.map(Self.color) }
    public var accent: Color? { resolution.palette.accent.map(Self.color) }
    public var surface: Color? { resolution.palette.surface.map(Self.color) }

    @MainActor public var systemImageName: String? {
        guard let name = resolution.descriptor?.systemImageName else { return nil }
#if canImport(UIKit)
        return UIImage(systemName: name) == nil ? "app" : name
#elseif canImport(AppKit)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "app" : name
#else
        return name
#endif
    }

    public var contentInsets: EdgeInsets? {
        resolution.descriptor?.contentInsets.map {
            EdgeInsets(top: $0.top, leading: $0.leading, bottom: $0.bottom, trailing: $0.trailing)
        }
    }

    /// Native materials honor Reduce Transparency. The host's opaque background
    /// remains available when a material is suppressed.
    public var material: Material? {
        guard !reducesTransparency, let material = resolution.descriptor?.material else { return nil }
        switch material {
        case .ultraThin: return .ultraThinMaterial
        case .thin: return .thinMaterial
        case .regular: return .regularMaterial
        case .thick: return .thickMaterial
        case .ultraThick: return .ultraThickMaterial
        }
    }

    @MainActor public func font(for role: HostTypographyRole) -> Font? {
        guard let token = resolution.typography[role] else { return nil }
        if let installed = token.installedFont, Self.isFontAvailable(installed) {
            // relativeTo preserves Dynamic Type, including accessibility sizes.
            return Font.custom(installed.postScriptName, size: installed.basePointSize,
                               relativeTo: token.textStyle.swiftUI).weight(token.weight.swiftUI)
        }
        return .system(token.textStyle.swiftUI, design: token.design.swiftUI, weight: token.weight.swiftUI)
    }

    @MainActor public func usesInstalledFont(for role: HostTypographyRole) -> Bool {
        guard let font = resolution.typography[role]?.installedFont else { return false }
        return Self.isFontAvailable(font)
    }

#if canImport(UIKit)
    /// Resolves the same typed token for Hanlin's original UIKit consumers.
    /// A custom face is scaled once from its unscaled local font, using the
    /// token's semantic text style. SwiftUI.Font is never inspected or rescaled.
    @MainActor public func uiFont(for role: HostTypographyRole,
                                 compatibleWith traits: UITraitCollection? = nil) -> UIFont? {
        guard let token = resolution.typography[role] else { return nil }
        func weighted(_ descriptor: UIFontDescriptor) -> UIFontDescriptor {
            var traits = descriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any] ?? [:]
            traits[.weight] = token.weight.uiKit.rawValue
            return descriptor.addingAttributes([.traits: traits])
        }
        if let installed = token.installedFont, installed.isValid,
           let local = UIFont(name: installed.postScriptName, size: installed.basePointSize) {
            let unscaled = UIFont(descriptor: weighted(local.fontDescriptor), size: installed.basePointSize)
            return UIFontMetrics(forTextStyle: token.textStyle.uiKit)
                .scaledFont(for: unscaled, compatibleWith: traits)
        }
        let preferred = UIFont.preferredFont(forTextStyle: token.textStyle.uiKit, compatibleWith: traits)
        let designed = preferred.fontDescriptor.withDesign(token.design.uiKit) ?? preferred.fontDescriptor
        return UIFont(descriptor: weighted(designed), size: preferred.pointSize)
    }

    /// Explicitly carries a SwiftUI Dynamic Type override into UIKit. UIKit's
    /// automatic content-size adjustment remains available for OS trait changes.
    @MainActor public func uiFont(for role: HostTypographyRole, dynamicTypeSize: DynamicTypeSize) -> UIFont? {
        uiFont(for: role, compatibleWith: UITraitCollection(preferredContentSizeCategory: dynamicTypeSize.uiKit))
    }
#endif

    @MainActor var chatAppearance: HanlinChatAppearance {
        .init(composerAccent: accent, capabilityAccent: accent, toolAccent: accent,
              toolInk: foreground, toolSurface: surface, activeTitle: accent,
              userMessageBackground: resolution.palette.userMessageBackground.map(Self.color),
              userMessageForeground: resolution.palette.userMessageForeground.map(Self.color),
              conversationBackground: background, bodyFont: font(for: .body),
              headlineFont: font(for: .headline), sourceFont: font(for: .source),
              codeFont: font(for: .code), metadataFont: font(for: .metadata), composerFont: font(for: .composer))
    }

    private static func color(_ value: HostSurfaceColor) -> Color {
        Color(.sRGB, red: Double(value.red) / 255, green: Double(value.green) / 255,
              blue: Double(value.blue) / 255, opacity: Double(value.alpha) / 255)
    }

    @MainActor private static func isFontAvailable(_ value: HostInstalledFont) -> Bool {
        guard value.isValid else { return false }
#if canImport(UIKit)
        return UIFont(name: value.postScriptName, size: value.basePointSize) != nil
#elseif canImport(AppKit)
        return NSFont(name: value.postScriptName, size: value.basePointSize) != nil
#else
        return false
#endif
    }
}

private struct HanlinHostSurfaceKey: EnvironmentKey {
    static let defaultValue = HanlinHostSurface.original
}

public extension EnvironmentValues {
    var hanlinHostSurface: HanlinHostSurface {
        get { self[HanlinHostSurfaceKey.self] }
        set { self[HanlinHostSurfaceKey.self] = newValue }
    }
}

private struct HanlinHostSurfaceStyleModifier: ViewModifier {
    let descriptor: HostSurfaceDescriptor?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reducesTransparency
    @Environment(\.hanlinExplicitChatAppearance) private var appearance
    @Environment(\.hanlinHostColors) private var hostColors

    func body(content: Content) -> some View {
        let surface = HanlinHostSurface(descriptor, colorScheme: colorScheme, contrast: contrast,
                                       reducesTransparency: reducesTransparency)
        let resolvedAppearance = appearance.fillingMissing(with: surface.chatAppearance)
        content
            .environment(\.hanlinHostSurface, surface)
            .environment(\.hanlinChatAppearance, resolvedAppearance)
            .transformEnvironment(\.font) { font in
                if let bodyFont = resolvedAppearance.bodyFont { font = bodyFont }
            }
            .background { resolvedAppearance.conversationBackground ?? hostColors.background }
    }
}

public extension View {
    /// Applies the same trusted host tokens to history and the original chat.
    /// Explicit HanlinChatAppearance fields win for SwiftUI consumers of the
    /// merged appearance. UIKit Markdown, editor and search fonts resolve the
    /// typed host descriptor; opaque SwiftUI Font fields do not override them.
    /// The original Markdown configuration transform remains the final renderer
    /// override. Nil and unsupported descriptors preserve original values.
    /// The modifier identity is stable across switches.
    func hanlinHostSurfaceStyle(_ descriptor: HostSurfaceDescriptor?) -> some View {
        modifier(HanlinHostSurfaceStyleModifier(descriptor: descriptor))
    }
}

private extension HostTextStyle {
    var swiftUI: Font.TextStyle {
        switch self {
        case .body: .body
        case .headline: .headline
        case .subheadline: .subheadline
        case .title2: .title2
        case .title3: .title3
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }
}

private extension HostFontDesign {
    var swiftUI: Font.Design {
        switch self {
        case .standard: .default
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
}

private extension HostFontWeight {
    var swiftUI: Font.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

#if canImport(UIKit)
private extension HostTextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .body: .body
        case .headline: .headline
        case .subheadline: .subheadline
        case .title2: .title2
        case .title3: .title3
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        }
    }
}

private extension HostFontDesign {
    var uiKit: UIFontDescriptor.SystemDesign {
        switch self {
        case .standard: .default
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
}

private extension HostFontWeight {
    var uiKit: UIFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

private extension DynamicTypeSize {
    var uiKit: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        default: .large
        }
    }
}
#endif
#endif
