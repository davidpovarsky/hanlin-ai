import Foundation

/// Display metadata supplied by a trusted, installed host. These values never
/// register a renderer, load code, or grant access to a host capability.
public struct HostSurfaceDescriptor: Codable, Hashable, Sendable {
    public let schemaVersion: Int
    public let title: String
    public let systemImageName: String?
    public let palettes: HostSurfacePalettes
    public let typography: HostTypography
    public let contentInsets: HostDirectionalInsets?
    public let material: HostSurfaceMaterial?

    public init(schemaVersion: Int = 1, title: String, systemImageName: String? = nil,
                palettes: HostSurfacePalettes = .init(), typography: HostTypography = .init(),
                contentInsets: HostDirectionalInsets? = nil, material: HostSurfaceMaterial? = nil) {
        self.schemaVersion = schemaVersion; self.title = title; self.systemImageName = systemImageName
        self.palettes = palettes; self.typography = typography
        self.contentInsets = contentInsets; self.material = material
    }

    /// Unknown versions and malformed values fall back to the original surface.
    /// This does not affect the original profile or action-authority resolver.
    public var isSupported: Bool {
        schemaVersion == 1 && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && title.count <= 240 && (systemImageName?.count ?? 0) <= 160
            && typography.isValid && (contentInsets?.isValid ?? true)
    }
}

/// Byte components provide an exact, finite, bounded sRGB wire representation.
public struct HostSurfaceColor: Codable, Hashable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8
    public let alpha: UInt8
    public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
}

/// Every absent role inherits the original Hanlin component's semantic value.
public struct HostSurfacePalette: Codable, Hashable, Sendable {
    public let background: HostSurfaceColor?
    public let surface: HostSurfaceColor?
    public let foreground: HostSurfaceColor?
    public let secondaryForeground: HostSurfaceColor?
    public let accent: HostSurfaceColor?
    public let userMessageBackground: HostSurfaceColor?
    public let userMessageForeground: HostSurfaceColor?

    public init(background: HostSurfaceColor? = nil, surface: HostSurfaceColor? = nil,
                foreground: HostSurfaceColor? = nil, secondaryForeground: HostSurfaceColor? = nil,
                accent: HostSurfaceColor? = nil, userMessageBackground: HostSurfaceColor? = nil,
                userMessageForeground: HostSurfaceColor? = nil) {
        self.background = background; self.surface = surface; self.foreground = foreground
        self.secondaryForeground = secondaryForeground; self.accent = accent
        self.userMessageBackground = userMessageBackground; self.userMessageForeground = userMessageForeground
    }
}

public enum HostSurfaceColorScheme: String, Codable, Hashable, Sendable { case light, dark }

public struct HostSurfacePalettes: Codable, Hashable, Sendable {
    public let light: HostSurfacePalette
    public let dark: HostSurfacePalette?
    public let increasedContrastLight: HostSurfacePalette?
    public let increasedContrastDark: HostSurfacePalette?

    public init(light: HostSurfacePalette = .init(), dark: HostSurfacePalette? = nil,
                increasedContrastLight: HostSurfacePalette? = nil,
                increasedContrastDark: HostSurfacePalette? = nil) {
        self.light = light; self.dark = dark
        self.increasedContrastLight = increasedContrastLight
        self.increasedContrastDark = increasedContrastDark
    }

    public func palette(for scheme: HostSurfaceColorScheme, increasedContrast: Bool = false) -> HostSurfacePalette {
        switch scheme {
        case .light: return (increasedContrast ? increasedContrastLight : nil) ?? light
        // A missing dark palette inherits Hanlin's dark colors, never light-only branding.
        case .dark: return (increasedContrast ? increasedContrastDark : nil) ?? dark ?? .init()
        }
    }
}

public enum HostTypographyRole: String, Codable, CaseIterable, Hashable, Sendable {
    case body, headline, source, code, metadata, composer
}

public enum HostTextStyle: String, Codable, Hashable, Sendable {
    case body, headline, subheadline, title2, title3, callout, footnote, caption, caption2
}

public enum HostFontDesign: String, Codable, Hashable, Sendable { case standard, serif, rounded, monospaced }
public enum HostFontWeight: String, Codable, Hashable, Sendable { case regular, medium, semibold, bold }

/// The embedding app is responsible for font licensing and local registration.
/// The renderer checks actual font availability and otherwise uses system design.
/// This value is a PostScript name, never a file path, URL or download instruction.
public struct HostInstalledFont: Codable, Hashable, Sendable {
    public let postScriptName: String
    public let basePointSize: Double
    public init(postScriptName: String, basePointSize: Double) {
        self.postScriptName = postScriptName; self.basePointSize = basePointSize
    }
    public var isValid: Bool {
        !postScriptName.isEmpty && postScriptName.count <= 160
            && !postScriptName.contains("/") && !postScriptName.contains("\\")
            && !postScriptName.contains(":") && basePointSize.isFinite
            && (1...128).contains(basePointSize)
    }
}

public struct HostTypographyToken: Codable, Hashable, Sendable {
    public let textStyle: HostTextStyle
    public let design: HostFontDesign
    public let weight: HostFontWeight
    public let installedFont: HostInstalledFont?

    public init(_ textStyle: HostTextStyle, design: HostFontDesign = .standard,
                weight: HostFontWeight = .regular, installedFont: HostInstalledFont? = nil) {
        self.textStyle = textStyle; self.design = design; self.weight = weight; self.installedFont = installedFont
    }
    public var isValid: Bool { installedFont?.isValid ?? true }
}

public struct HostTypography: Codable, Hashable, Sendable {
    public let body: HostTypographyToken?
    public let headline: HostTypographyToken?
    public let source: HostTypographyToken?
    public let code: HostTypographyToken?
    public let metadata: HostTypographyToken?
    public let composer: HostTypographyToken?

    public init(body: HostTypographyToken? = nil, headline: HostTypographyToken? = nil,
                source: HostTypographyToken? = nil, code: HostTypographyToken? = nil,
                metadata: HostTypographyToken? = nil, composer: HostTypographyToken? = nil) {
        self.body = body; self.headline = headline; self.source = source
        self.code = code; self.metadata = metadata; self.composer = composer
    }

    public subscript(_ role: HostTypographyRole) -> HostTypographyToken? {
        switch role {
        case .body: body
        case .headline: headline
        case .source: source
        case .code: code
        case .metadata: metadata
        case .composer: composer
        }
    }
    public var isValid: Bool { HostTypographyRole.allCases.allSatisfy { self[$0]?.isValid ?? true } }
}

public struct HostDirectionalInsets: Codable, Hashable, Sendable {
    public let top: Double
    public let leading: Double
    public let bottom: Double
    public let trailing: Double
    public init(top: Double, leading: Double, bottom: Double, trailing: Double) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }
    public var isValid: Bool {
        [top, leading, bottom, trailing].allSatisfy { $0.isFinite && (0...128).contains($0) }
    }
}

public enum HostSurfaceMaterial: String, Codable, Hashable, Sendable {
    case ultraThin, thin, regular, thick, ultraThick
}

public enum HostPresentationContentKind: String, Codable, CaseIterable, Hashable, Sendable {
    case generic, torah, documents, research
}

public struct HostContentProfileBinding: Codable, Hashable, Sendable {
    public let contentKind: HostPresentationContentKind
    public let profile: PresentationReference
    public init(_ contentKind: HostPresentationContentKind, profile: PresentationReference) {
        self.contentKind = contentKind; self.profile = profile
    }
}

/// Current host styling is deliberately separate from persisted message profiles.
/// Resolving it cannot mutate a historical profile, catalog version or permission.
public struct HostSurfaceResolution: Hashable, Sendable {
    public let descriptor: HostSurfaceDescriptor?
    public let palette: HostSurfacePalette
    public let typography: HostTypography

    public init(_ descriptor: HostSurfaceDescriptor?, colorScheme: HostSurfaceColorScheme = .light,
                increasedContrast: Bool = false) {
        let supported = descriptor.flatMap { $0.isSupported ? $0 : nil }
        self.descriptor = supported
        palette = supported?.palettes.palette(for: colorScheme, increasedContrast: increasedContrast) ?? .init()
        typography = supported?.typography ?? .init()
    }
}
