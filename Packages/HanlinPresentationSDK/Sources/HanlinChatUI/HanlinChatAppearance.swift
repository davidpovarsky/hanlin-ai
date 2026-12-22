#if canImport(SwiftUI)
import HanlinPlatformContracts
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

    init(hostColors: HanlinHostColors) {
        self.init(composerAccent: hostColors.accent, composerHighlight: hostColors.accent,
            capabilityAccent: hostColors.accent, toolAccent: hostColors.accent,
            toolInk: hostColors.foreground, toolSurface: hostColors.surface, activeTitle: hostColors.accent,
            shimmerColors: hostColors.accent.map { accent in [0, 0.2, 0.6, 1, 0.6, 0.2, 0].map { accent.opacity($0) } },
            userMessageBackground: hostColors.accent, userMessageForeground: hostColors.accentForeground,
            conversationBackground: hostColors.background)
    }

    public static let original = Self()
}

private struct HanlinChatAppearanceKey: EnvironmentKey {
    static let defaultValue = HanlinChatAppearance.original
}

public extension EnvironmentValues {
    var hanlinChatAppearance: HanlinChatAppearance {
        // The embedding app's colours stand behind every explicit value, so chat
        // components need no second lookup. With no host colours nothing changes.
        get {
            let explicit = hanlinExplicitChatAppearance
            var fallback = HanlinChatAppearance(hostColors: hanlinHostColors)
            // The host's text was chosen for the host's accent, not for a bubble colour set by hand.
            if explicit.userMessageBackground != nil { fallback.userMessageForeground = nil }
            return explicit.fillingMissing(with: fallback)
        }
        set { self[HanlinChatAppearanceKey.self] = newValue }
    }

    /// Only what was set by hand. Code that merges and writes the appearance back must
    /// read this one, or the host's colours turn into explicit values and win.
    internal var hanlinExplicitChatAppearance: HanlinChatAppearance { self[HanlinChatAppearanceKey.self] }
}

public extension View {
    /// Applies to the full original conversation or any selected SDK component.
    /// It does not mutate global appearance or another host's configuration.
    func hanlinChatAppearance(_ appearance: HanlinChatAppearance) -> some View {
        environment(\.hanlinChatAppearance, appearance)
    }
}
#endif
