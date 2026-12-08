#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import HanlinPresentationKit
import HanlinRichUI

/// Composes the existing live renderer's nativeComponent extension point.
/// Existing host overrides run first; unsupported leaves return nil to the
/// original renderer. Local preview policy, assets and action authority stay
/// with OpenUIRendererConfiguration and OpenUINativeActions.
@MainActor public enum HanlinOpenUIComponentOverride {
    public static func applying(
        _ style: HanlinComponentStyle,
        to configuration: OpenUIRendererConfiguration = .bundled
    ) -> OpenUIRendererConfiguration {
        guard style == .suiss, style.isAvailable, configuration.policy == .live else {
            return configuration
        }
        return OpenUIRendererConfiguration(
            resourceDirectory: configuration.resourceDirectory,
            policy: configuration.policy,
            onPreviewAction: configuration.onPreviewAction,
            nativeComponent: { element, actions in
                if let original = configuration.nativeComponent?(element, actions) {
                    return original
                }
                return component(for: element, actions: actions, style: style)
            }, editorialStyle: configuration.editorialStyle,
            bundledPreviewImage: configuration.bundledPreviewImage
        )
    }

    static func component(for element: OpenUINativeElement, actions: OpenUINativeActions,
                          style: HanlinComponentStyle) -> AnyView? {
        switch element.typeName {
        case "Input":
            guard let kind = HanlinComponentInputKind(
                rawValue: element.properties["type"]?.string ?? "text"
            ) else { return nil }
            return AnyView(HanlinComponentTextInput(
                fieldLabel(element), placeholder: element.properties["placeholder"]?.string ?? "",
                text: textBinding(for: element, actions: actions), kind: kind, style: style
            ).disabled(!element.isEnabled))
        case "TextArea":
            // The original native renderer currently owns explicit rows. Do
            // not advertise a new interpretation of the upstream schema.
            guard element.properties["rows"] == nil || element.properties["rows"] == .null else {
                return nil
            }
            return AnyView(HanlinComponentTextArea(
                fieldLabel(element), placeholder: element.properties["placeholder"]?.string ?? "",
                text: textBinding(for: element, actions: actions), style: style
            ).disabled(!element.isEnabled))
        case "Button":
            guard let title = element.properties["label"]?.string,
                  let variant = HanlinComponentButtonVariant(
                    rawValue: element.properties["variant"]?.string ?? "primary"
                  ) else { return nil }
            let type = element.properties["type"]?.string ?? "normal"
            guard type == "normal" || type == "destructive" else { return nil }
            return AnyView(HanlinComponentButton(
                title, variant: variant, role: type == "destructive" ? .destructive : nil,
                style: style, action: {
                    guard element.isEnabled else { return }
                    actions.performAction()
                }
            ).disabled(!element.isEnabled))
        default:
            return nil
        }
    }

    static func textBinding(for element: OpenUINativeElement,
                            actions: OpenUINativeActions) -> Binding<String> {
        Binding(
            get: {
                actions.value(fallback: element.properties["currentValue"])?.string
                    ?? element.properties["defaultValue"]?.string ?? ""
            },
            set: { value in
                guard element.isEnabled else { return }
                actions.setValue(.string(value))
            }
        )
    }

    private static func fieldLabel(_ element: OpenUINativeElement) -> String {
        if let placeholder = element.properties["placeholder"]?.string, !placeholder.isEmpty {
            return placeholder
        }
        return element.properties["name"]?.string ?? ""
    }
}
#endif
