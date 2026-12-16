#if targetEnvironment(simulator)
import Foundation
import HanlinChatUI
import ObjectiveC
import SwiftUI
import UIKit

/// Opt-in observation of the original mounted UI, including genuine Release builds.
/// This never changes a trait, font, frame, editor value, focus, or layout.
@MainActor
struct HanlinDynamicTypeAcceptanceProbe: View {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["HANLIN_DYNAMIC_TYPE_ACCEPTANCE_PROBE"] == "1"
    }

    // Last attached render inputs are distinct from the live frame/font readback.
    // Keep these scalars on the original editor without changing UI state.
    // This opt-in simulator association is released with that same editor.
    private static var composerLayoutKey: UInt8 = 0

    static func observeComposerLayout(_ editor: UITextView, fields: [String: Double]) {
        guard isEnabled else { return }
        objc_setAssociatedObject(editor, &composerLayoutKey, fields as NSDictionary,
                                 .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static func composerLayout(for editor: UITextView) -> [String: Double]? {
        objc_getAssociatedObject(editor, &composerLayoutKey) as? [String: Double]
    }

    private static var workspaceGeometryKey: UInt8 = 0

    static func observeWorkspaceGeometry(_ editor: UITextView, fields: [String: Double]) {
        guard isEnabled else { return }
        objc_setAssociatedObject(editor, &workspaceGeometryKey, fields as NSDictionary,
                                 .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static func workspaceGeometry(for editor: UITextView) -> [String: Double]? {
        objc_getAssociatedObject(editor, &workspaceGeometryKey) as? [String: Double]
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ReadbackView(swiftUICategory: categoryName)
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

        func makeUIView(context: Context) -> ReadbackUIView {
            let view = ReadbackUIView()
            view.swiftUICategory = swiftUICategory
            return view
        }

        func updateUIView(_ uiView: ReadbackUIView, context: Context) {
            uiView.swiftUICategory = swiftUICategory
        }
    }

    private final class ReadbackUIView: UIView {
        var swiftUICategory = "unknown"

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
                let mountedViews = descendants(of: window)
                let editors = mountedViews.compactMap { view -> [String: Any]? in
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
                        "nativeInteractionEnabled": editor.isUserInteractionEnabled,
                        "nativeEditable": editor.isEditable,
                        "nativeAccessibilityElement": editor.isAccessibilityElement,
                        "nativeAccessibilityElementsHidden": editor.accessibilityElementsHidden,
                        "selectionLocation": editor.selectedRange.location,
                        "selectionLength": editor.selectedRange.length,
                        "textUTF16Length": editor.textStorage.length,
                        "hasMarkedText": editor.markedTextRange != nil,
                        "allSelected": editor.selectedRange.location == 0 && editor.selectedRange.length > 0
                            && editor.selectedRange.length == editor.textStorage.length,
                        "scrollEnabled": editor.isScrollEnabled,
                        "isPlaceholder": !editor.hasText || editor.textColor == UIColor.placeholderText,
                        "insetTop": Double(editor.textContainerInset.top),
                        "insetBottom": Double(editor.textContainerInset.bottom)
                    ]
                    var ancestor = editor.superview
                    var depth = 1
                    var ancestorGates = [[String: Any]]()
                    while let current = ancestor, depth <= 64 {
                        if !current.isUserInteractionEnabled || current.accessibilityElementsHidden {
                            ancestorGates.append([
                                "depth": depth,
                                "type": String(describing: type(of: current)),
                                "interactionEnabled": current.isUserInteractionEnabled,
                                "accessibilityElementsHidden": current.accessibilityElementsHidden
                            ])
                        }
                        ancestor = current.superview
                        depth += 1
                    }
                    fields["ancestorGates"] = ancestorGates
                    if let layout = HanlinDynamicTypeAcceptanceProbe.composerLayout(for: editor) {
                        fields["composerLayout"] = layout
                        fields["composerLayoutObservationPhase"] = "last-attached-render-inputs"
                    }
                    if let geometry = HanlinDynamicTypeAcceptanceProbe.workspaceGeometry(for: editor) {
                        fields["workspaceGeometry"] = geometry
                        fields["workspaceGeometryObservationPhase"] = "last-attached-workspace-inputs"
                    }
                    if let font = editor.font {
                        fields["fontPointSize"] = Double(font.pointSize)
                        fields["fontLineHeight"] = Double(font.lineHeight)
                    }
                    return fields
                }
                let navigationBars = mountedViews.compactMap { view -> [String: Double]? in
                    guard let bar = view as? UINavigationBar,
                          visibleFrame(of: bar, in: window) != nil else { return nil }
                    return rectangle(screenFrame(of: bar, in: window))
                }
                return encode([
                    "schema": 1,
                    "status": "ready",
                    "swiftUICategory": swiftUICategory,
                    "interfaceOrientation": window.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? UIInterfaceOrientation.unknown.rawValue,
                    "windowCategory": window.traitCollection.preferredContentSizeCategory.rawValue,
                    "windowFrame": rectangle(screenFrame(of: window, in: window)),
                    "keyboardFrame": rectangle(keyboardFrame),
                    "navigationBars": navigationBars,
                    "historyFooter": historyFooterReadback(in: mountedViews, window: window),
                    "editors": editors
                ])
            }
            set { /* Observation cannot replace the original editor's AX value. */ }
        }

        private func historyFooterReadback(in mountedViews: [UIView], window: UIWindow) -> [String: [String: Any]] {
            let identifiers = ["hanlin-vision-tab", "hanlin-settings-tab"]
            var buttonsByIdentifier: [String: [UIButton]] = [:]
            for case let button as UIButton in mountedViews {
                guard button.window === window,
                      let identifier = button.accessibilityIdentifier,
                      identifiers.contains(identifier) else { continue }
                buttonsByIdentifier[identifier, default: []].append(button)
            }

            var readback: [String: [String: Any]] = [:]
            for identifier in identifiers {
                let buttons = buttonsByIdentifier[identifier] ?? []
                readback[identifier] = [
                    "attachedCount": buttons.count,
                    // Record the total while limiting detailed duplicate samples.
                    "buttons": buttons.prefix(2).map { historyFooterButtonReadback($0, in: window) }
                ]
            }
            return readback
        }

        private func historyFooterButtonReadback(_ button: UIButton, in window: UIWindow) -> [String: Any] {
            var ancestor = button.superview
            var depth = 1
            var gates = [[String: Any]]()
            while let current = ancestor, depth <= 64, gates.count < 8 {
                let transparent = current.alpha <= 0.01
                if current.isHidden || transparent || current.clipsToBounds
                    || !current.isUserInteractionEnabled || current.accessibilityElementsHidden {
                    gates.append([
                        "depth": depth,
                        "type": String(describing: type(of: current)),
                        "isHidden": current.isHidden,
                        "isTransparent": transparent,
                        "clipsToBounds": current.clipsToBounds,
                        "isUserInteractionEnabled": current.isUserInteractionEnabled,
                        "accessibilityElementsHidden": current.accessibilityElementsHidden
                    ])
                }
                ancestor = current.superview
                depth += 1
            }
            return [
                "frame": diagnosticRectangle(screenFrame(of: button, in: window)),
                "visibleFrame": diagnosticRectangle(visibleFrame(of: button, in: window)),
                "isHidden": button.isHidden,
                "isTransparent": button.alpha <= 0.01,
                "isEnabled": button.isEnabled,
                "isUserInteractionEnabled": button.isUserInteractionEnabled,
                "isAccessibilityElement": button.isAccessibilityElement,
                "accessibilityElementsHidden": button.accessibilityElementsHidden,
                "ancestorGates": gates,
                "ancestorScanTruncated": ancestor != nil
            ]
        }

        private func diagnosticRectangle(_ frame: CGRect?) -> Any {
            guard let frame else { return NSNull() }
            let values = rectangle(frame)
            guard values.values.allSatisfy(\.isFinite) else { return NSNull() }
            return values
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
