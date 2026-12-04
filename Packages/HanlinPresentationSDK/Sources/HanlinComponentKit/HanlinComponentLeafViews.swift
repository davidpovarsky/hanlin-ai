#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(EsuissUI) && canImport(UIKit)
import EsuissUI
#endif

/// A native Button with optional upstream styling. The caller retains action
/// ownership, disabled state and localization; no gesture dispatch is added.
@MainActor public struct HanlinComponentButton: View {
    private let title: String
    private let variant: HanlinComponentButtonVariant
    private let role: ButtonRole?
    private let style: HanlinComponentStyle
    private let action: @MainActor () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    public init(_ title: String, variant: HanlinComponentButtonVariant = .primary,
                role: ButtonRole? = nil, style: HanlinComponentStyle = .native,
                action: @escaping @MainActor () -> Void) {
        self.title = title
        self.variant = variant
        self.role = role
        self.style = style
        self.action = action
    }

    public var body: some View {
        #if canImport(EsuissUI) && canImport(UIKit)
        if style == .suiss, !dynamicTypeSize.isAccessibilitySize,
           !reduceTransparency, contrast != .increased {
            // The upstream style has a one-line, fixed-height label. Ask for
            // its real ideal width; a narrow proposal selects the native label
            // below rather than truncating or shrinking user-authored text.
            ViewThatFits(in: .horizontal) {
                Button(title, role: role, action: action)
                    .buttonStyle(EsuissUI.VariantButtonStyle(upstreamVariant, size: .lg))
                    .fixedSize(horizontal: true, vertical: false)
                nativeButton
            }
        } else {
            nativeButton
        }
        #else
        nativeButton
        #endif
    }

    private var nativeButton: some View {
        Button(role: role, action: action) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }

    #if canImport(EsuissUI) && canImport(UIKit)
    private var upstreamVariant: EsuissUI.VariantButtonStyle.Variant {
        if role == .destructive { return .destructive }
        switch variant {
        case .primary: return .default
        case .secondary: return .secondary
        case .tertiary: return .ghost
        }
    }
    #endif
}

/// A native field whose Binding remains owned by the caller. Passwords retain
/// SecureField semantics; keyboard selection never changes the stored value.
@MainActor public struct HanlinComponentTextInput: View {
    private let label: String
    private let placeholder: String
    private let kind: HanlinComponentInputKind
    private let style: HanlinComponentStyle
    @Binding private var text: String

    public init(_ label: String, placeholder: String = "", text: Binding<String>,
                kind: HanlinComponentInputKind = .text,
                style: HanlinComponentStyle = .native) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.kind = kind
        self.style = style
    }

    public var body: some View {
        Group {
            if kind == .password {
                SecureField(label, text: $text, prompt: Text(placeholder))
            } else {
                #if canImport(UIKit)
                TextField(label, text: $text, prompt: Text(placeholder))
                    .keyboardType(keyboardType)
                #else
                TextField(label, text: $text, prompt: Text(placeholder))
                #endif
            }
        }
        .modifier(HanlinComponentFieldAppearance(style: style))
        .frame(minHeight: 44)
    }

    #if canImport(UIKit)
    private var keyboardType: UIKeyboardType {
        switch kind {
        case .number: return .decimalPad
        case .email: return .emailAddress
        case .url: return .URL
        case .text, .password: return .default
        }
    }
    #endif
}

/// The original vertical TextField and 3...8 visible-line behavior. The pinned
/// upstream TextareaStyle forces 1...8 lines, so its InputStyle supplies the
/// appearance here without changing Hanlin's native text-area sizing contract.
@MainActor public struct HanlinComponentTextArea: View {
    private let label: String
    private let placeholder: String
    private let style: HanlinComponentStyle
    @Binding private var text: String

    public init(_ label: String, placeholder: String = "", text: Binding<String>,
                style: HanlinComponentStyle = .native) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.style = style
    }

    public var body: some View {
        TextField(label, text: $text, prompt: Text(placeholder), axis: .vertical)
            .lineLimit(3...8)
            .modifier(HanlinComponentFieldAppearance(style: style))
            .frame(minHeight: 44)
    }
}

/// Both styles decorate the existing semantic field, including its focus,
/// selection, RTL layout and keyboard. No animation, timer or state store is
/// introduced. Native styling handles increased contrast and transparency
/// reduction rather than overriding the user's accessibility choices.
private struct HanlinComponentFieldAppearance: ViewModifier {
    let style: HanlinComponentStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        #if canImport(EsuissUI) && canImport(UIKit)
        if style == .suiss, !dynamicTypeSize.isAccessibilitySize,
           !reduceTransparency, contrast != .increased {
            content.textFieldStyle(EsuissUI.InputStyle())
        } else {
            content.textFieldStyle(.roundedBorder)
        }
        #else
        content.textFieldStyle(.roundedBorder)
        #endif
    }
}
#endif
