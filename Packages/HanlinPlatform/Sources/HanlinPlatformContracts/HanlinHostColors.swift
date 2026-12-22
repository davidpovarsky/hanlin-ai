#if canImport(SwiftUI)
import SwiftUI

/// The colours of the app that embeds Hanlin's screens. Every value is optional;
/// nil keeps that component's original colour, so a host that sets nothing sees
/// exactly the original look. A `Color` may itself be dynamic: SwiftUI resolves
/// its light, dark and increased-contrast values where it is drawn.
/// Errors, warnings, provider logos and code highlighting never use these values.
///
/// It lives in this package because every Hanlin UI module already depends on it.
public struct HanlinHostColors: Equatable, Sendable {
    /// Behind a whole screen, list or form.
    public var background: Color?
    /// Rows, cards and panels on that background.
    public var surface: Color?
    public var foreground: Color?
    public var secondaryForeground: Color?
    public var separator: Color?
    public var accent: Color?
    /// Text and symbols drawn on a fill of `accent`.
    public var accentForeground: Color?

    public init(background: Color? = nil, surface: Color? = nil,
                foreground: Color? = nil, secondaryForeground: Color? = nil,
                separator: Color? = nil, accent: Color? = nil, accentForeground: Color? = nil) {
        self.background = background; self.surface = surface
        self.foreground = foreground; self.secondaryForeground = secondaryForeground
        self.separator = separator; self.accent = accent; self.accentForeground = accentForeground
    }

    public static let original = Self()

    public func fillingMissing(with fallback: Self) -> Self {
        .init(background: background ?? fallback.background, surface: surface ?? fallback.surface,
              foreground: foreground ?? fallback.foreground,
              secondaryForeground: secondaryForeground ?? fallback.secondaryForeground,
              separator: separator ?? fallback.separator, accent: accent ?? fallback.accent,
              accentForeground: accentForeground ?? fallback.accentForeground)
    }
}

private struct HanlinHostColorsKey: EnvironmentKey {
    static let defaultValue = HanlinHostColors.original
}

public extension EnvironmentValues {
    /// Sheets, popovers and pushed screens inherit it. A `UIHostingController`
    /// starts a new environment: apply `hanlinHostColors(_:)` to its root view.
    var hanlinHostColors: HanlinHostColors {
        get { self[HanlinHostColorsKey.self] }
        set { self[HanlinHostColorsKey.self] = newValue }
    }
}

/// A host colour with the component's original colour as its fallback, for
/// fills, backgrounds and text. It reads the environment where it is drawn.
public struct HanlinHostStyle: ShapeStyle {
    private enum Role { case original, background, surface, foreground, accent, accentForeground }
    private let role: Role
    private let original: Color
    private var alpha: Double = 1
    private init(role: Role, original: Color) { self.role = role; self.original = original }

    /// The component's own colour, for a condition whose other branch is a host colour.
    public static func original(_ color: Color) -> Self { .init(role: .original, original: color) }
    public static func background(or original: Color) -> Self { .init(role: .background, original: original) }
    public static func surface(or original: Color) -> Self { .init(role: .surface, original: original) }
    public static func foreground(or original: Color) -> Self { .init(role: .foreground, original: original) }
    public static func accent(or original: Color) -> Self { .init(role: .accent, original: original) }
    public static func accentForeground(or original: Color) -> Self {
        .init(role: .accentForeground, original: original)
    }

    /// Keeps the type, so both branches of a condition can be faded.
    public func opacity(_ value: Double) -> Self {
        var copy = self; copy.alpha *= value; return copy
    }

    public func resolve(in environment: EnvironmentValues) -> Color {
        color(in: environment.hanlinHostColors)
    }

    public func color(in colors: HanlinHostColors) -> Color {
        let color = base(in: colors)
        return alpha == 1 ? color : color.opacity(alpha)
    }

    private func base(in colors: HanlinHostColors) -> Color {
        switch role {
        case .original: original
        case .background: colors.background ?? original
        case .surface: colors.surface ?? original
        case .foreground: colors.foreground ?? original
        case .accent: colors.accent ?? original
        case .accentForeground: colors.accentForeground ?? original
        }
    }
}

private struct HanlinSecondaryForeground<Original: ShapeStyle>: ViewModifier {
    let original: Original
    @Environment(\.hanlinHostColors) private var colors

    func body(content: Content) -> some View {
        // Not a HanlinHostStyle: `.secondary` is relative to the current foreground
        // style, so resolving it from inside that same style would refer to itself.
        content.foregroundStyle(colors.secondaryForeground.map { AnyShapeStyle($0) } ?? AnyShapeStyle(original))
    }
}

private struct HanlinHostText: ViewModifier {
    let color: KeyPath<HanlinHostColors, Color?> & Sendable
    @Environment(\.hanlinHostColors) private var colors

    func body(content: Content) -> some View {
        if let color = colors[keyPath: color] { content.foregroundStyle(color) } else { content }
    }
}

private struct HanlinHostTint: ViewModifier {
    let original: Color?
    @Environment(\.hanlinHostColors) private var colors

    func body(content: Content) -> some View {
        // `tint(nil)` would clear a tint set further out, so nothing is applied then.
        if let tint = colors.accent ?? original { content.tint(tint) } else { content }
    }
}

private struct HanlinHostProminentLabel: ViewModifier {
    @Environment(\.hanlinHostColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        // The system writes white on any tint, which is unreadable on a light accent.
        // A disabled button has no accent fill, so it keeps the system's text.
        if let text = colors.accentForeground {
            content.foregroundStyle(isEnabled ? AnyShapeStyle(text) : AnyShapeStyle(.secondary))
        } else {
            content
        }
    }
}

private struct HanlinHostShadow: ViewModifier {
    let style: HanlinHostStyle
    let radius: CGFloat
    @Environment(\.hanlinHostColors) private var colors

    func body(content: Content) -> some View { content.shadow(color: style.color(in: colors), radius: radius) }
}

private struct HanlinHostScreen: ViewModifier {
    @Environment(\.hanlinHostColors) private var colors

    func body(content: Content) -> some View {
        // Untouched without a host colour: even `.automatic` would override a
        // screen that hides its own list background.
        if let background = colors.background {
            content.scrollContentBackground(.hidden).background(background)
        } else {
            content
        }
    }
}

public extension View {
    /// Gives this subtree, and what it presents, the embedding app's colours.
    func hanlinHostColors(_ colors: HanlinHostColors) -> some View {
        modifier(HanlinHostTint(original: nil)).environment(\.hanlinHostColors, colors)
    }

    /// The host's screen background behind a list, form or scroll view.
    func hanlinHostScreen() -> some View { modifier(HanlinHostScreen()) }

    /// The host's tint, or the screen's original one.
    func hanlinHostTint(or original: Color) -> some View { modifier(HanlinHostTint(original: original)) }

    /// Readable label for a prominent button filled with the host's accent.
    func hanlinHostProminentLabel() -> some View { modifier(HanlinHostProminentLabel()) }

    /// A shadow in a brand colour, which follows the host's accent.
    func hanlinHostShadow(_ style: HanlinHostStyle, radius: CGFloat) -> some View {
        modifier(HanlinHostShadow(style: style, radius: radius))
    }

    /// Text the system colours by itself, such as a row's label. Untouched without a host colour.
    func hanlinHostPrimaryText() -> some View { modifier(HanlinHostText(color: \.foreground)) }

    /// The same for a section header, footer or row value.
    func hanlinHostSecondaryText() -> some View { modifier(HanlinHostText(color: \.secondaryForeground)) }

    /// Secondary text in the host's colour, or in the original style.
    func hanlinSecondaryForeground() -> some View {
        modifier(HanlinSecondaryForeground(original: HierarchicalShapeStyle.secondary))
    }

    func hanlinSecondaryForeground(or original: Color) -> some View {
        modifier(HanlinSecondaryForeground(original: original))
    }
}

/// Which host colour a list's rows stand on.
public enum HanlinHostRowSurface: Sendable {
    /// Grouped lists and forms: rows are cards.
    case card
    /// Plain lists: rows are the screen itself.
    case screen
}

/// Rows on the host's colours. A row that sets its own background keeps it.
/// The colour must be set here, inside the list: SwiftUI ignores a row background
/// that is applied to the list from outside.
public struct HanlinHostRows<Content: View>: View {
    private let rows: HanlinHostRowSurface
    private let content: Content
    @Environment(\.hanlinHostColors) private var colors

    public init(_ rows: HanlinHostRowSurface = .card, @ViewBuilder content: () -> Content) {
        self.rows = rows; self.content = content()
    }

    public var body: some View {
        content
            // nil is the system's own row background and separator.
            .listRowBackground(rows == .card ? colors.surface : colors.background)
            .listRowSeparatorTint(colors.separator)
    }
}

/// The system `List`, in the host's colours when it has any.
public struct HanlinHostList<Content: View>: View {
    private let rows: HanlinHostRowSurface
    private let content: Content

    public init(rows: HanlinHostRowSurface = .card, @ViewBuilder content: () -> Content) {
        self.rows = rows; self.content = content()
    }

    public var body: some View {
        List { HanlinHostRows(rows) { content } }.hanlinHostScreen()
    }
}

/// The system `Form`, in the host's colours when it has any.
public struct HanlinHostForm<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        Form { HanlinHostRows { content } }.hanlinHostScreen()
    }
}
#endif
