#if targetEnvironment(simulator)
import Foundation
import HanlinChatUI
import SwiftUI
import UIKit

/// Opt-in observation of the original mounted UI, including genuine Release builds.
/// This never changes a trait, font, frame, editor value, focus, or layout.
@MainActor
struct HanlinDynamicTypeAcceptanceProbe: View {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] == "1"
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ReadbackView(swiftUICategory: categoryName,
                     swiftUIReduceMotion: reduceMotion,
                     swiftUIReduceTransparency: reduceTransparency,
                     swiftUIVoiceOver: voiceOver,
                     swiftUIColorScheme: colorScheme == .dark ? "dark" : "light")
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(false)
    }

    private var categoryName: String {
        switch dynamicTypeSize {
        case .xSmall: "xSmall"
        case .small: "small"
        case .medium: "medium"
        case .large: "large"
        case .xLarge: "xLarge"
        case .xxLarge: "xxLarge"
        case .xxxLarge: "xxxLarge"
        case .accessibility1: "accessibility1"
        case .accessibility2: "accessibility2"
        case .accessibility3: "accessibility3"
        case .accessibility4: "accessibility4"
        case .accessibility5: "accessibility5"
        default: "unknown"
        }
    }

    private struct ReadbackView: UIViewRepresentable {
        let swiftUICategory: String
        let swiftUIReduceMotion: Bool
        let swiftUIReduceTransparency: Bool
        let swiftUIVoiceOver: Bool
        let swiftUIColorScheme: String

        func makeUIView(context: Context) -> ReadbackUIView {
            let view = ReadbackUIView()
            updateUIView(view, context: context)
            return view
        }

        func updateUIView(_ uiView: ReadbackUIView, context: Context) {
            uiView.swiftUICategory = swiftUICategory
            uiView.swiftUIReduceMotion = swiftUIReduceMotion
            uiView.swiftUIReduceTransparency = swiftUIReduceTransparency
            uiView.swiftUIVoiceOver = swiftUIVoiceOver
            uiView.swiftUIColorScheme = swiftUIColorScheme
        }
    }

    private final class ReadbackUIView: UIView {
        var swiftUICategory = "unknown"
        var swiftUIReduceMotion = false
        var swiftUIReduceTransparency = false
        var swiftUIVoiceOver = false
        var swiftUIColorScheme = "unknown"

        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            isUserInteractionEnabled = false
            isAccessibilityElement = true
            accessibilityTraits = .staticText
            accessibilityIdentifier = "hanlin-dynamic-type-runtime"
            accessibilityLabel = "Mounted Dynamic Type diagnostics"
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        // A UIWindow with no constraints on its keyboard guide can report a
        // zero layoutFrame even with a visible keyboard. UIKit reports the
        // complete end frame, including predictions, in screen coordinates.
        private var keyboardFrame = CGRect.zero

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self, name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
            center.removeObserver(self, name: UIResponder.keyboardDidShowNotification, object: nil)
            keyboardFrame = .zero
            guard window != nil else { return }
            for name in [UIResponder.keyboardDidChangeFrameNotification, UIResponder.keyboardDidShowNotification] {
                center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: name, object: nil)
            }
        }

        @objc private func keyboardChanged(_ notification: Notification) {
            guard let window,
                  let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            if let screen = notification.object as? UIScreen, screen !== window.screen { return }
            keyboardFrame = frame
        }

        // No draft text is collected or exposed.
        override var accessibilityValue: String? {
            get {
                guard let window else {
                    return encode(["schema": 1, "status": "awaiting-window",
                                   "swiftUICategory": swiftUICategory])
                }
                let editors = descendants(of: window).compactMap { view -> [String: Any]? in
                    guard let editor = view as? MultilineInnerTextView,
                          ["hanlin-chat-input", "hanlin-composer-surface"]
                            .contains(editor.accessibilityIdentifier ?? ""),
                          let visibleFrame = visibleFrame(of: editor, in: window) else { return nil }
                    let frame = screenFrame(of: editor, in: window)
                    var fields: [String: Any] = [
                        "identifier": editor.accessibilityIdentifier ?? "",
                        "identity": String(describing: ObjectIdentifier(editor)),
                        "frame": rectangle(frame),
                        "visibleFrame": rectangle(visibleFrame),
                        "category": editor.traitCollection.preferredContentSizeCategory.rawValue,
                        "isAccessibilityCategory": editor.traitCollection.preferredContentSizeCategory.isAccessibilityCategory,
                        "adjustsFont": editor.adjustsFontForContentSizeCategory,
                        "firstResponder": editor.isFirstResponder,
                        "allSelected": editor.selectedRange.location == 0 && editor.selectedRange.length > 0
                            && editor.selectedRange.length == editor.textStorage.length,
                        "scrollEnabled": editor.isScrollEnabled,
                        "isPlaceholder": !editor.hasText || editor.textColor == UIColor.placeholderText,
                        "insetTop": Double(editor.textContainerInset.top),
                        "insetBottom": Double(editor.textContainerInset.bottom)
                    ]
                    if let font = editor.font {
                        fields["fontPointSize"] = Double(font.pointSize)
                        fields["fontLineHeight"] = Double(font.lineHeight)
                    }
                    return fields
                }
                return encode([
                    "schema": 1,
                    "status": "ready",
                    "swiftUICategory": swiftUICategory,
                    "interfaceOrientation": window.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? UIInterfaceOrientation.unknown.rawValue,
                    "windowCategory": window.traitCollection.preferredContentSizeCategory.rawValue,
                    "accessibility": [
                        "systemReduceMotion": UIAccessibility.isReduceMotionEnabled,
                        "systemReduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
                        "systemVoiceOver": UIAccessibility.isVoiceOverRunning,
                        "swiftUIReduceMotion": swiftUIReduceMotion,
                        "swiftUIReduceTransparency": swiftUIReduceTransparency,
                        "swiftUIVoiceOver": swiftUIVoiceOver,
                        "swiftUIColorScheme": swiftUIColorScheme,
                        "windowColorScheme": window.traitCollection.userInterfaceStyle == .dark ? "dark"
                            : window.traitCollection.userInterfaceStyle == .light ? "light" : "unspecified"
                    ],
                    "windowFrame": rectangle(screenFrame(of: window, in: window)),
                    "keyboardFrame": rectangle(keyboardFrame),
                    "editors": editors
                ])
            }
            set { /* Observation cannot replace the original editor's AX value. */ }
        }

        private func descendants(of view: UIView) -> [UIView] {
            view.subviews.flatMap { [$0] + descendants(of: $0) }
        }

        private func screenFrame(of view: UIView, in window: UIWindow) -> CGRect {
            window.screen.coordinateSpace.convert(view.convert(view.bounds, to: window), from: window)
        }

        private func visibleFrame(of view: UIView, in window: UIWindow) -> CGRect? {
            guard view.window === window else { return nil }
            var visible = view.convert(view.bounds, to: window).intersection(window.bounds)
            var ancestor: UIView? = view
            while let current = ancestor {
                guard !current.isHidden, current.alpha > 0.01 else { return nil }
                if current.clipsToBounds {
                    visible = visible.intersection(current.convert(current.bounds, to: window))
                }
                ancestor = current.superview
            }
            guard !visible.isNull, !visible.isEmpty else { return nil }
            return window.screen.coordinateSpace.convert(visible, from: window)
        }

        private func rectangle(_ frame: CGRect) -> [String: Double] {
            ["x": Double(frame.origin.x), "y": Double(frame.origin.y),
             "width": Double(frame.width), "height": Double(frame.height)]
        }

        private func encode(_ fields: [String: Any]) -> String {
            guard JSONSerialization.isValidJSONObject(fields),
                  let data = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]),
                  let value = String(data: data, encoding: .utf8) else {
                // Nonfinite/missing measurements must fail acceptance, never become
                // invented dimensions or an observed requested-category constant.
                return "{\"schema\":1,\"status\":\"invalid-measurement\"}"
            }
            return value
        }
    }
}
#endif
