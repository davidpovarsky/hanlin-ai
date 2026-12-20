import SwiftUI
import HanlinPresentationKit

public extension HanlinMorphGeometry {
    /// The same value participates in viewport budgeting and native input layout.
    static func inputHeadroom(isExpanded: Bool, hasQuote: Bool = false,
                              topInset: CGFloat = HanlinMorphStyle.inputTopInset) -> CGFloat {
        guard isExpanded else { return 0 }
        // Quote cards start at their bounds. Native glyphs start below an
        // eight-point text inset plus the font's optical leading.
        let visibleInset: CGFloat = hasQuote ? 0 : 8 + 3
        return 8 - visibleInset - topInset
    }
}

/// A stable full-width editor above the SDK control row. Hosts may insert
/// accessories before the editor without replacing its native text view.
public struct HanlinComposerRows<Content: View>: View {
    private let headroom: CGFloat
    private let spacing: CGFloat
    private let content: Content

    public init(isExpanded: Bool, spacing: CGFloat, hasQuote: Bool = false,
                topInset: CGFloat = HanlinMorphStyle.inputTopInset,
                @ViewBuilder content: () -> Content) {
        self.headroom = HanlinMorphGeometry.inputHeadroom(isExpanded: isExpanded,
            hasQuote: hasQuote, topInset: topInset)
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .frame(maxWidth: .infinity)
            .padding(.top, headroom)
    }
}

public extension HanlinMorphGeometry {
    static func showsEditorExpansion(text: String, naturalHeight: CGFloat, isExpanded: Bool,
                                     isBusy: Bool = false) -> Bool {
        // Telegram-iOS ChatTextInputPanelNode.swift:4600–4608.
        let isTallPanel = naturalHeight.isFinite && naturalHeight >= 70.0
        let inputHasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return !isBusy && (isExpanded || (isTallPanel && inputHasText))
    }
}

// Telegram-iOS ChatTextInputPanelNode.swift:4571–4581, 4615–4625.
private struct EditorButtonPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1.0)
            .animation(configuration.isPressed ? nil : .easeInOut(duration: 0.25), value: configuration.isPressed)
    }
}

private struct EditorButtonReveal: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        content.opacity(hidden ? 0 : 1).blur(radius: hidden ? 6 : 0)
    }
}

public struct HanlinEditorExpansionButton: View {
    let isExpanded: Bool
    let hebrew: Bool?
    let action: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isExpanded: Bool, hebrew: Bool? = nil, action: @escaping () -> Void) {
        self.isExpanded = isExpanded
        self.hebrew = hebrew
        self.action = action
    }

    public var body: some View {
        let he = hebrew ?? (locale.language.languageCode?.identifier == "he")
        Button(action: action) {
            (isExpanded ? HanlinTelegramAssets.smallscreen30 : HanlinTelegramAssets.fullscreen30)
                .frame(width: 30, height: 30)
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(EditorButtonPress())
        .accessibilityIdentifier("hanlin-composer-expand-editor")
        .accessibilityLabel(isExpanded ? (he ? "הקטנת שדה ההודעה" : "Collapse message editor")
                                    : (he ? "הגדלת שדה ההודעה" : "Expand message editor"))
        .transition(reduceMotion ? .opacity : .modifier(active: EditorButtonReveal(hidden: true), identity: EditorButtonReveal(hidden: false)))
    }
}
