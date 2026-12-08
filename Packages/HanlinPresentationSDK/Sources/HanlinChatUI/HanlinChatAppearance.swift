#if canImport(SwiftUI)
import SwiftUI

/// Per-view overrides for the original Hanlin surfaces. Nil retains that
/// component's original light/dark color, material, geometry and animation.
/// Environment scoping lets independent embeds use different appearances.
public struct HanlinChatAppearance: Sendable {
    public var composerAccent: Color?
    public var composerHighlight: Color?
    public var capabilityAccent: Color?
    public var toolAccent: Color?
    public var toolInk: Color?
    public var toolSurface: Color?
    public var activeTitle: Color?
    public var shimmerColors: [Color]?
    /// Optional single highlight; an explicit gradient takes precedence.
    /// Nil inherits the scoped host accent, then the neutral adaptive sweep.
    public var shimmerColor: Color? = nil
    public var userMessageBackground: Color?
    public var userMessageForeground: Color?
    public var temporaryMessageBackground: Color?
    public var temporaryMessageForeground: Color?
    public var conversationBackground: Color?
    public var bodyFont: Font?
    public var headlineFont: Font?
    public var sourceFont: Font?
    public var codeFont: Font?
    public var metadataFont: Font?
    public var composerFont: Font?

    public init(composerAccent: Color? = nil, composerHighlight: Color? = nil,
                capabilityAccent: Color? = nil, toolAccent: Color? = nil,
                toolInk: Color? = nil, toolSurface: Color? = nil,
                activeTitle: Color? = nil, shimmerColors: [Color]? = nil,
                userMessageBackground: Color? = nil, userMessageForeground: Color? = nil,
                temporaryMessageBackground: Color? = nil, temporaryMessageForeground: Color? = nil) {
        self.init(composerAccent: composerAccent, composerHighlight: composerHighlight,
            capabilityAccent: capabilityAccent, toolAccent: toolAccent, toolInk: toolInk,
            toolSurface: toolSurface, activeTitle: activeTitle, shimmerColors: shimmerColors,
            userMessageBackground: userMessageBackground, userMessageForeground: userMessageForeground,
            temporaryMessageBackground: temporaryMessageBackground, temporaryMessageForeground: temporaryMessageForeground,
            conversationBackground: nil)
    }

    /// Explicit new token argument keeps the original initializer reference unambiguous.
    public init(composerAccent: Color? = nil, composerHighlight: Color? = nil,
                capabilityAccent: Color? = nil, toolAccent: Color? = nil,
                toolInk: Color? = nil, toolSurface: Color? = nil,
                activeTitle: Color? = nil, shimmerColors: [Color]? = nil,
                userMessageBackground: Color? = nil, userMessageForeground: Color? = nil,
                temporaryMessageBackground: Color? = nil, temporaryMessageForeground: Color? = nil,
                conversationBackground: Color?, bodyFont: Font? = nil, headlineFont: Font? = nil,
                sourceFont: Font? = nil, codeFont: Font? = nil, metadataFont: Font? = nil,
                composerFont: Font? = nil) {
        self.composerAccent = composerAccent; self.composerHighlight = composerHighlight
        self.capabilityAccent = capabilityAccent; self.toolAccent = toolAccent
        self.toolInk = toolInk; self.toolSurface = toolSurface
        self.activeTitle = activeTitle; self.shimmerColors = shimmerColors
        self.userMessageBackground = userMessageBackground; self.userMessageForeground = userMessageForeground
        self.temporaryMessageBackground = temporaryMessageBackground
        self.temporaryMessageForeground = temporaryMessageForeground
        self.conversationBackground = conversationBackground; self.bodyFont = bodyFont
        self.headlineFont = headlineFont; self.sourceFont = sourceFont; self.codeFont = codeFont
        self.metadataFont = metadataFont; self.composerFont = composerFont
    }

    /// Existing explicit component values take precedence over host defaults.
    public func fillingMissing(with fallback: Self) -> Self {
        var result = self
        result.composerAccent = composerAccent ?? fallback.composerAccent
        result.composerHighlight = composerHighlight ?? fallback.composerHighlight
        result.capabilityAccent = capabilityAccent ?? fallback.capabilityAccent
        result.toolAccent = toolAccent ?? fallback.toolAccent
        result.toolInk = toolInk ?? fallback.toolInk
        result.toolSurface = toolSurface ?? fallback.toolSurface
        result.activeTitle = activeTitle ?? fallback.activeTitle
        result.shimmerColors = shimmerColors ?? fallback.shimmerColors
        result.shimmerColor = shimmerColor ?? fallback.shimmerColor
        result.userMessageBackground = userMessageBackground ?? fallback.userMessageBackground
        result.userMessageForeground = userMessageForeground ?? fallback.userMessageForeground
        result.temporaryMessageBackground = temporaryMessageBackground ?? fallback.temporaryMessageBackground
        result.temporaryMessageForeground = temporaryMessageForeground ?? fallback.temporaryMessageForeground
        result.conversationBackground = conversationBackground ?? fallback.conversationBackground
        result.bodyFont = bodyFont ?? fallback.bodyFont
        result.headlineFont = headlineFont ?? fallback.headlineFont
        result.sourceFont = sourceFont ?? fallback.sourceFont
        result.codeFont = codeFont ?? fallback.codeFont
        result.metadataFont = metadataFont ?? fallback.metadataFont
        result.composerFont = composerFont ?? fallback.composerFont
        return result
    }

    /// Both Original and Dot Orb use this exact gradient policy. The
    /// host descriptor is optional, unlike SwiftUI's implicit system-blue
    /// accent. An unconfigured application therefore remains neutral.
    public func resolvedShimmerColors(explicit: [Color]? = nil, hostAccent: Color? = nil) -> [Color] {
        if let explicit, explicit.count >= 2 { return explicit }
        if let shimmerColors, shimmerColors.count >= 2 { return shimmerColors }
        let highlight = shimmerColor ?? hostAccent ?? toolAccent ?? composerAccent
            ?? Color.primary.opacity(0.75)
        return [0.0, 0.2, 0.6, 1.0, 0.6, 0.2, 0.0].map { highlight.opacity($0) }
    }

    /// One scoped accent for inference controls and their glow. Explicit
    /// per-component overrides win; otherwise the parent owns the color.
    public func resolvedComposerControlAccent(explicit: Color? = nil,
                                             hostAccent: Color? = nil,
                                             fallback: Color = .accentColor) -> Color {
        explicit ?? composerHighlight ?? composerAccent ?? hostAccent ?? fallback
    }

    public static let original = Self()
}

private struct HanlinChatAppearanceKey: EnvironmentKey {
    static let defaultValue = HanlinChatAppearance.original
}

public extension EnvironmentValues {
    var hanlinChatAppearance: HanlinChatAppearance {
        get { self[HanlinChatAppearanceKey.self] }
        set { self[HanlinChatAppearanceKey.self] = newValue }
    }
}

public extension View {
    /// Applies to the full original conversation or any selected SDK component.
    /// It does not mutate global appearance or another host's configuration.
    func hanlinChatAppearance(_ appearance: HanlinChatAppearance) -> some View {
        environment(\.hanlinChatAppearance, appearance)
    }

    /// Set just the shimmer highlight without replacing other appearance
    /// tokens. Existing explicitly supplied gradient colors still win.
    func hanlinShimmerColor(_ color: Color?) -> some View {
        transformEnvironment(\.hanlinChatAppearance) { $0.shimmerColor = color }
    }
}
#endif
