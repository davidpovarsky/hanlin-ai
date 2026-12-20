// Telegram-iOS 4334a025cfdfcbf10ed5d98d5f07914797e7c19f, Telegram Messenger.
// RichTextAttachmentScreen.swift — edit-only port. See TelegramExpandedInput.md.
// Keep Telegram's navigation and canvas layout separate from the host input bubble.
#if canImport(UIKit)
import SwiftUI
import UIKit

@MainActor
struct ExpandedInputConfiguration {
    var presented: Binding<Bool>
    var accessories: AnyView
    var actions: AnyView
    var environment: EnvironmentValues
}

public extension NativeMultilineTextEditor {
    func expandedInput<Accessories: View, Actions: View>(isPresented: Binding<Bool>,
        @ViewBuilder accessories: () -> Accessories,
        @ViewBuilder actions: () -> Actions) -> Self {
        var editor = self
        editor.expandedInputConfiguration = .init(presented: isPresented,
            accessories: AnyView(accessories()), actions: AnyView(actions()),
            environment: EnvironmentValues())
        return editor
    }
}

/// A stable UIKit parent keeps SwiftUI's representable in place during the modal handoff.
public final class HanlinEditorMount: UIView {
    let editor: MultilineInnerTextView
    private var screen: RichTextAttachmentScreen?
    private var configuration: ExpandedInputConfiguration?
    private var pending: Task<Void, Never>?

    init(editor: MultilineInnerTextView) {
        self.editor = editor
        super.init(frame: .zero)
        isAccessibilityElement = false
        addSubview(editor)
    }
    required init?(coder: NSCoder) { fatalError() }
    public override var canBecomeFirstResponder: Bool { editor.canBecomeFirstResponder }
    public override func becomeFirstResponder() -> Bool { editor.becomeFirstResponder() }
    public override func resignFirstResponder() -> Bool { editor.resignFirstResponder() }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if editor.superview === self { editor.frame = bounds }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { update(configuration) }
    }

    func update(_ configuration: ExpandedInputConfiguration?) {
        self.configuration = configuration
        guard configuration?.presented.wrappedValue == true || screen != nil else { return }
        pending?.cancel()
        pending = Task { @MainActor [weak self] in
            guard !Task.isCancelled, let self else { return }
            if let configuration = self.configuration, configuration.presented.wrappedValue {
                if let screen = self.screen {
                    screen.update(configuration)
                } else {
                    self.openExpandedInput(configuration)
                }
            } else {
                self.screen?.dismissEditor(animated: true)
            }
        }
    }

    // ChatControllerNode.openExpandedInput: the live editor is the document.
    private func openExpandedInput(_ configuration: ExpandedInputConfiguration) {
        guard var controller = window?.rootViewController else { return }
        while let next = controller.presentedViewController, !next.isBeingDismissed { controller = next }
        let editorScreen = RichTextAttachmentScreen(mode: .edit(initialDocument: editor), configuration: configuration)
        editorScreen.onDismiss = { [weak self] in
            guard let self else { return }
            self.screen = nil
            self.setNeedsLayout()
            self.editor.setNeedsLayout()
            self.update(self.configuration)
        }
        screen = editorScreen
        editorScreen.presentModal(in: controller, mount: self)
    }

    func detach() {
        pending?.cancel()
        configuration = nil
        screen?.dismissEditor(animated: false)
    }
}

// Display/NavigationModalContainer uses a scroll node whose content starts one
// viewport down. Keep its coordinates at the boundary of the UIKit adapter.
@MainActor
private enum ContainedViewLayoutTransition {
    enum Curve { case easeInOut, spring }
    case immediate
    case animated(duration: Double, curve: Curve)

    var isAnimated: Bool {
        if case .animated = self { return true }
        return false
    }

    func setFrame(view: UIView, frame: CGRect) {
        if view.frame != frame { view.frame = frame }
    }

    func updateAlpha(node: UIView, alpha: CGFloat, beginWithCurrentState: Bool = false) {
        guard case let .animated(duration, _) = self else { node.alpha = alpha; return }
        UIView.animate(withDuration: duration, delay: 0, options: beginWithCurrentState ? [.beginFromCurrentState, .curveEaseInOut] : .curveEaseInOut) {
            node.alpha = alpha
        }
    }

    func animatePositionAdditive(node: UIView, offset: CGPoint) {
        guard case let .animated(duration, _) = self else { return }
        node.transform = CGAffineTransform(translationX: offset.x, y: offset.y)
        UIView.animate(springDuration: duration, bounce: 0) { node.transform = .identity }
    }

    func updatePosition(node: RichTextAttachmentScreenComponent.View, position: CGPoint,
                        beginWithCurrentState: Bool, completion: @escaping (Bool) -> Void) {
        let change = { node.transform = CGAffineTransform(translationX: position.x - node.position.x, y: position.y - node.position.y) }
        guard case let .animated(duration, _) = self else { change(); completion(true); return }
        UIView.animate(withDuration: duration, delay: 0,
                       options: beginWithCurrentState ? [.curveEaseInOut, .beginFromCurrentState] : .curveEaseInOut,
                       animations: change, completion: completion)
    }
}

@MainActor
private struct NavigationModalContainer {
    var container: RichTextAttachmentScreenComponent.View
    var dim: UIView
    var bounds: CGRect { dim.bounds }

    func layout(size: CGSize, safeInsets: UIEdgeInsets, inputHeight: CGFloat, regular: Bool) -> (CGRect, CGFloat, UIEdgeInsets) {
        let layout = (size: size, inputHeight: Optional(inputHeight), safeInsets: safeInsets)
        let containerFrame: CGRect
        if regular {
            self.dim.backgroundColor = UIColor(white: 0.0, alpha: 0.4)
            self.container.clipsToBounds = true
            self.container.layer.cornerRadius = 38.0
            self.container.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            let verticalInset: CGFloat = 44.0

            let maxSide = max(layout.size.width, layout.size.height)
            let minSide = min(layout.size.width, layout.size.height)
            var containerSize = CGSize(width: min(layout.size.width - 20.0, floor(maxSide / 2.0)), height: min(layout.size.height, minSide) - verticalInset * 2.0)
            // Keep a useful writing area in a short split window above a docked keyboard.
            let minimumVisible = min(size.height - inputHeight, 320.0)
            let centered = (size.height + containerSize.height) * 0.5
            if min(centered, size.height - inputHeight) - (size.height - containerSize.height) * 0.5 < minimumVisible {
                containerSize.height = min(size.height, max(containerSize.height, 2 * (inputHeight + minimumVisible) - size.height))
            }
            containerFrame = CGRect(origin: CGPoint(x: floor((layout.size.width - containerSize.width) / 2.0), y: floor((layout.size.height - containerSize.height) / 2.0)), size: containerSize)
            var adjustedInputHeight: CGFloat?
            if let inputHeightValue = layout.inputHeight {
                adjustedInputHeight = max(0.0, inputHeightValue - (layout.size.height - containerFrame.maxY))
            }
            return (containerFrame, adjustedInputHeight ?? 0, .zero)
        }
        self.dim.backgroundColor = UIColor(white: 0.0, alpha: 0.25)
        self.container.clipsToBounds = true
        let isLandscape = size.width > size.height
        self.container.layer.cornerRadius = isLandscape ? 0 : 38

        if layout.safeInsets.bottom.isZero {
            self.container.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        } else {
            self.container.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }
        let topInset = isLandscape ? 0 : 10 + safeInsets.top
        containerFrame = CGRect(x: 0, y: topInset, width: size.width, height: size.height - topInset)
        return (containerFrame, inputHeight, safeInsets)
    }

    func animateIn(transition: ContainedViewLayoutTransition) {
        transition.updateAlpha(node: self.dim, alpha: 1.0)
        transition.animatePositionAdditive(node: self.container, offset: CGPoint(x: 0.0, y: self.bounds.height + self.container.bounds.height / 2.0 - (self.container.position.y - self.bounds.height)))
    }

    @discardableResult
    func dismiss(transition: ContainedViewLayoutTransition, completion: @escaping () -> Void) -> ContainedViewLayoutTransition {
        if transition.isAnimated {
            let alphaTransition: ContainedViewLayoutTransition = .animated(duration: 0.25, curve: .easeInOut)
            let positionTransition: ContainedViewLayoutTransition = .animated(duration: 0.25, curve: .easeInOut)
            alphaTransition.updateAlpha(node: self.dim, alpha: 0.0, beginWithCurrentState: true)
            positionTransition.updatePosition(node: self.container, position: CGPoint(x: self.container.position.x, y: self.bounds.height + self.container.bounds.height / 2.0 + self.bounds.height), beginWithCurrentState: true, completion: { _ in
                completion()
            })
            return positionTransition
        }
        completion()
        return transition
    }
}

// UIKit adapter for the one canvas protocol call used in the edit pass.
private extension MultilineInnerTextView {
    enum CaretReveal { case ifNeeded(ContainedViewLayoutTransition) }

    func update(size: CGSize, insets: UIEdgeInsets, contentMargins: UIEdgeInsets,
                scrollIndicatorInsets: UIEdgeInsets?, caretReveal: CaretReveal) {
        let content = UIEdgeInsets(top: insets.top + contentMargins.top, left: 0,
                                   bottom: insets.bottom + contentMargins.bottom, right: 0)
        if contentInset != content {
            contentInset = content
            verticalScrollIndicatorInsets = scrollIndicatorInsets ?? insets
        }
        if markedTextRange == nil { scrollRangeToVisible(selectedRange) }
    }
}

@MainActor
private final class RichTextAttachmentScreenComponent {
    let overNavigationContainer = UIView()

    struct Environment {
        let inputHeight: CGFloat
        let safeInsets: UIEdgeInsets
        let navigationHeight: CGFloat
    }

    final class View: UIView {
        var position: CGPoint { CGPoint(x: center.x, y: center.y + (superview?.bounds.height ?? 0)) }
        private var component: RichTextAttachmentScreenComponent?
        private var isUpdating = false
        private var appliedEditorLayout: (size: CGSize, insets: UIEdgeInsets, margins: UIEdgeInsets)?
        let editor: MultilineInnerTextView
        let topEdgeEffectView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        let gradient = CAGradientLayer()
        let leftNavActionsBar = UIHostingController(rootView: AnyView(EmptyView()))
        let rightNavActionsBar = UIHostingController(rootView: AnyView(EmptyView()))
        let accessories = UIHostingController(rootView: AnyView(EmptyView()))
        let actionBar = UIHostingController(rootView: AnyView(EmptyView()))

        init(editor: MultilineInnerTextView) {
            self.editor = editor
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        // The Telegram canvas scrolls behind the bottom row. Give its
        // controls first refusal, including after UIKit keyboard relayout.
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard isUserInteractionEnabled, !isHidden, alpha > 0.01, bounds.contains(point) else { return nil }
            let row = actionBar.viewIfLoaded
            let result: UIView?
            if let row, row.superview === self, row.frame.contains(point),
               let target = row.hitTest(convert(point, to: row), with: event) {
                result = target
            } else {
                result = super.hitTest(point, with: event)
            }
            #if targetEnvironment(simulator)
            if let row, row.frame.contains(point), event != nil {
                let target = result.map { String(describing: type(of: $0)) } ?? "nil"
                hanlinThinkingTrace("hit point \(point) bar \(row.frame) target \(target) editor \(result?.isDescendant(of: editor) == true)")
            }
            #endif
            return result
        }

        func isPanGestureEnabled() -> Bool {
            if editor.isDecelerating || editor.contentOffset.y > -editor.adjustedContentInset.top + 1 { return false }
            return !editor.isFirstResponder
        }

        func update(component: RichTextAttachmentScreenComponent, availableSize: CGSize,
                    environment: Environment, transition: ContainedViewLayoutTransition) -> CGSize {
            guard !isUpdating else { return availableSize }
            self.isUpdating = true
            defer { self.isUpdating = false }

            if self.component == nil {
                self.addSubview(editor)
                self.topEdgeEffectView.isUserInteractionEnabled = false
                self.addSubview(self.topEdgeEffectView)
            }
            self.component = component
            if component.overNavigationContainer.superview == nil {
                self.addSubview(component.overNavigationContainer)
            }
            transition.setFrame(view: component.overNavigationContainer, frame: CGRect(origin: .zero, size: CGSize(width: availableSize.width, height: environment.navigationHeight)))
            let leftNavActionsBarSize = CGSize(width: 44, height: 44)
            let rightNavActionsBarSize = CGSize(width: 88, height: 44)
            let leftNavActionsBarFrame: CGRect
            leftNavActionsBarFrame = CGRect(origin: CGPoint(x: environment.safeInsets.left + 16.0, y: 16.0), size: leftNavActionsBarSize)
            if let leftNavActionsBarView = self.leftNavActionsBar.view {
                var leftNavActionsBarTransition = transition
                if leftNavActionsBarView.superview !== component.overNavigationContainer {
                    let isMoving = leftNavActionsBarView.superview != nil
                    component.overNavigationContainer.addSubview(leftNavActionsBarView)
                    if isMoving {
                        leftNavActionsBarTransition = .immediate
                    }
                }
                leftNavActionsBarTransition.setFrame(view: leftNavActionsBarView, frame: leftNavActionsBarFrame)
            }
            let rightNavActionsBarFrame = CGRect(origin: CGPoint(x: availableSize.width - (environment.safeInsets.right + 16.0) - rightNavActionsBarSize.width, y: 16.0), size: rightNavActionsBarSize)
            if let rightNavActionsBarView = self.rightNavActionsBar.view {
                if rightNavActionsBarView.superview == nil {
                    component.overNavigationContainer.addSubview(rightNavActionsBarView)
                }
                transition.setFrame(view: rightNavActionsBarView, frame: rightNavActionsBarFrame)
            }
            let emojiPanelHeight: CGFloat = 0
            let editorTop = environment.navigationHeight
            let editorFrame = CGRect(x: environment.safeInsets.left, y: 0.0,
                                     width: availableSize.width - environment.safeInsets.left - environment.safeInsets.right,
                                     height: availableSize.height)
            self.editor.frame = editorFrame
            let tabBarBottomInset = max(environment.inputHeight, emojiPanelHeight)
            var sideInset: CGFloat = 12.0
            if tabBarBottomInset <= 28.0 {
                sideInset = 20.0
            }
            let bottomRowInsets = environment.safeInsets
            let actionBarSize = CGSize(width: max(0, availableSize.width - sideInset * 2 - bottomRowInsets.left - bottomRowInsets.right), height: 44)
            let aiButtonWidth: CGFloat = 0
            var bottomInset = max(environment.inputHeight, emojiPanelHeight, environment.safeInsets.bottom)
            let actionBarFrame = CGRect(origin: CGPoint(x: sideInset + bottomRowInsets.left + aiButtonWidth, y: availableSize.height - bottomInset - 6.0 - actionBarSize.height), size: actionBarSize)
            if let actionBarView = self.actionBar.view {
                if actionBarView.superview == nil {
                    self.addSubview(actionBarView)
                }
                transition.setFrame(view: actionBarView, frame: actionBarFrame)
            }
            if accessories.view.superview == nil { addSubview(accessories.view) }
            if subviews.last !== actionBar.view { bringSubviewToFront(actionBar.view) }
            let accessoryHeight = min(max(0, actionBarFrame.minY - editorTop - 60),
                accessories.sizeThatFits(in: CGSize(width: actionBarSize.width, height: availableSize.height)).height)
            accessories.view.frame = CGRect(x: actionBarFrame.minX, y: actionBarFrame.minY - accessoryHeight,
                                           width: actionBarSize.width, height: accessoryHeight)
            bottomInset += accessoryHeight
            bottomInset += 6.0 + actionBarSize.height + 6.0

            // The editor no longer tracks the keyboard; supply the bottom obstruction as a scroll inset.
            // Only one of (system keyboard / emoji panel) is up at a time (the emoji panel uses an
            // EmptyInputView, so inputHeight ≈ 0 while it shows); the home-indicator safe area is the floor.
            let editorInsets = UIEdgeInsets(top: editorTop, left: 0.0, bottom: bottomInset + 16.0, right: 0.0)
            let editorMargins = UIEdgeInsets(top: 12.0, left: 0.0, bottom: 12.0, right: 0.0)

            if appliedEditorLayout?.size != editorFrame.size || appliedEditorLayout?.insets != editorInsets {
                self.editor.update(size: editorFrame.size,
                                   insets: editorInsets,
                                   contentMargins: editorMargins,
                                   // Explicit because the protocol carries no default: the concrete
                                   // view's `= nil` is not part of the requirement.
                                   scrollIndicatorInsets: nil,
                                   // THIS pass is where the caret is revealed, against the insets it
                                   // is applying — so when the keyboard raises the bottom band, one
                                   // pass both applies it and brings the caret out from under it, on
                                   // the keyboard's own duration and curve.
                                   caretReveal: .ifNeeded(transition))
                self.appliedEditorLayout = (editorFrame.size, editorInsets, editorMargins)
            }

            // Top edge effect (mirrors ComposePollScreen): a blurred gradient at the screen top that content
            // fades under. Content color = the screen background (themed list.plainBackgroundColor).
            let edgeEffectHeight: CGFloat = 88.0
            let topEdgeEffectFrame = CGRect(origin: .zero, size: CGSize(width: availableSize.width, height: edgeEffectHeight))
            transition.setFrame(view: self.topEdgeEffectView, frame: topEdgeEffectFrame)
            gradient.frame = topEdgeEffectView.bounds
            return availableSize
        }
    }
}

private final class RichTextAttachmentScreen: UIViewController {
    enum Mode { case edit(initialDocument: MultilineInnerTextView) }
    private let editor: MultilineInnerTextView
    private weak var mount: HanlinEditorMount?
    private var configuration: ExpandedInputConfiguration
    private let component = RichTextAttachmentScreenComponent()
    private let container: RichTextAttachmentScreenComponent.View
    private let dim = UIView()
    private var modal: NavigationModalContainer { .init(container: container, dim: dim) }
    private var leftNavActionsBar: UIHostingController<AnyView> { container.leftNavActionsBar }
    private var rightNavActionsBar: UIHostingController<AnyView> { container.rightNavActionsBar }
    private var accessories: UIHostingController<AnyView> { container.accessories }
    private var actionBar: UIHostingController<AnyView> { container.actionBar }
    private let originalInsets: UIEdgeInsets
    private let originalTextInsets: UIEdgeInsets
    private let originalAdjustment: UIScrollView.ContentInsetAdjustmentBehavior
    private let originalScroll: Bool
    private var closing = false
    var onDismiss: (() -> Void)?

    init(mode: Mode, configuration: ExpandedInputConfiguration) {
        switch mode {
        case let .edit(initialDocument):
            self.editor = initialDocument
            self.container = RichTextAttachmentScreenComponent.View(editor: initialDocument)
        }
        self.configuration = configuration
        self.originalInsets = editor.contentInset
        self.originalTextInsets = editor.textContainerInset
        self.originalAdjustment = editor.contentInsetAdjustmentBehavior
        self.originalScroll = editor.isScrollEnabled
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    func presentModal(in controller: UIViewController, mount: HanlinEditorMount) {
        self.mount = mount
        let focused = editor.isFirstResponder
        let selection = editor.selectedRange
        controller.addChild(self)
        view.frame = controller.view.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.accessibilityViewIsModal = true
        view.accessibilityIdentifier = "hanlin-rich-text-attachment-screen"
        controller.view.addSubview(view)
        didMove(toParent: controller)
        view.addSubview(dim)
        view.addSubview(container)
        container.backgroundColor = .systemBackground
        container.layer.cornerCurve = .continuous
        editor.usesExpandedViewport = true
        // Horizontal scroll insets translate the entire canvas and crop the
        // leading Hebrew glyph. Let TextKit wrap within the actual margins.
        editor.contentInsetAdjustmentBehavior = .never
        editor.textContainerInset = UIEdgeInsets(top: originalTextInsets.top, left: 16,
            bottom: originalTextInsets.bottom, right: 16)
        editor.isScrollEnabled = true
        container.gradient.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        container.gradient.locations = [0, 0.68, 1]
        container.topEdgeEffectView.layer.mask = container.gradient
        for host in [accessories, actionBar, leftNavActionsBar, rightNavActionsBar] {
            addChild(host)
            host.safeAreaRegions = []
            host.view.backgroundColor = .clear
            host.didMove(toParent: self)
        }
        let outsideTap = UITapGestureRecognizer(target: self, action: #selector(close))
        dim.addGestureRecognizer(outsideTap)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        pan.delegate = self
        container.addGestureRecognizer(pan)
        update(configuration)
        view.layoutIfNeeded()
        if focused && !editor.isFirstResponder { editor.becomeFirstResponder() }
        if editor.markedTextRange == nil, editor.selectedRange != selection { editor.selectedRange = selection }
        if editor.markedTextRange == nil {
            editor.setContentOffset(CGPoint(x: 0, y: -editor.adjustedContentInset.top), animated: false)
            editor.scrollRangeToVisible(selection)
        }
        if !UIAccessibility.isReduceMotionEnabled {
            dim.alpha = 0
            modal.animateIn(transition: .animated(duration: 0.5, curve: .spring))
        }
    }

    func update(_ configuration: ExpandedInputConfiguration) {
        guard !closing else { return }
        self.configuration = configuration
        let he = configuration.environment.layoutDirection == .rightToLeft
        func content<V: View>(_ value: V) -> AnyView {
            AnyView(HanlinModelHostedView(content: value, environment: configuration.environment))
        }
        leftNavActionsBar.rootView = content(
            Button { [weak self] in self?.close() } label: {
                HanlinTelegramAssets.close.frame(width: 44, height: 44)
            }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(he ? "הקטנת שדה ההודעה" : "Collapse message editor")
            .accessibilityIdentifier("hanlin-composer-expand-editor"))
        rightNavActionsBar.rootView = content(
            HStack(spacing: 0) {
                Button { [weak self] in self?.performHistory(redo: false) } label: {
                    HanlinTelegramAssets.undo.frame(width: 44, height: 44)
                }.disabled(editor.undoManager?.canUndo != true)
                .accessibilityLabel(he ? "ביטול" : "Undo").accessibilityIdentifier("hanlin-editor-undo")
                Button { [weak self] in self?.performHistory(redo: true) } label: {
                    HanlinTelegramAssets.redo.frame(width: 44, height: 44)
                }.disabled(editor.undoManager?.canRedo != true)
                .accessibilityLabel(he ? "ביצוע חוזר" : "Redo").accessibilityIdentifier("hanlin-editor-redo")
            }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule))
        accessories.rootView = content(configuration.accessories)
        actionBar.rootView = content(configuration.actions)
        view.setNeedsLayout()
    }

    private func performHistory(redo: Bool) {
        guard editor.markedTextRange == nil else { return }
        if redo { editor.undoManager?.redo() } else { editor.undoManager?.undo() }
        update(configuration)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        dim.frame = view.bounds
        let safe = view.safeAreaInsets
        let keyboard = view.keyboardLayoutGuide.layoutFrame
        let inputHeight = keyboard.height > safe.bottom ? max(0, view.bounds.height - keyboard.minY) : 0
        let regular = traitCollection.horizontalSizeClass == .regular
        let (frame, obstruction, insets) = modal.layout(size: view.bounds.size, safeInsets: safe, inputHeight: inputHeight, regular: regular)
        container.bounds = CGRect(origin: .zero, size: frame.size)
        container.center = CGPoint(x: frame.midX, y: frame.midY)
        _ = container.update(component: component, availableSize: frame.size,
                             environment: .init(inputHeight: obstruction, safeInsets: insets, navigationHeight: 64),
                             transition: .immediate)
    }

    // The native delegate continuously syncs the authoritative draft, including on close.
    @objc private func close() {
        // The Hanlin bridge owns the live document instead of an off-screen draft.
        // Commit selection before its compact mount takes over the next layout.
        if editor.markedTextRange == nil {
            editor.delegate?.textViewDidChangeSelection?(editor)
        }
        configuration.presented.wrappedValue = false
    }
    override func accessibilityPerformEscape() -> Bool { close(); return true }

    func dismissEditor(animated: Bool) {
        if closing && animated { return }
        closing = true
        let finish = { [weak self] in
            guard let self, self.parent != nil else { return }
            let focused = self.editor.isFirstResponder
            self.editor.usesExpandedViewport = false
            self.editor.contentInsetAdjustmentBehavior = self.originalAdjustment
            self.editor.textContainerInset = self.originalTextInsets
            self.editor.contentInset = self.originalInsets
            self.editor.verticalScrollIndicatorInsets = .zero
            self.editor.isScrollEnabled = self.originalScroll
            self.editor.setContentOffset(.zero, animated: false)
            if let mount = self.mount {
                mount.addSubview(self.editor)
                self.editor.frame = mount.bounds
                if focused && mount.window != nil && !self.editor.isFirstResponder { self.editor.becomeFirstResponder() }
                if self.editor.markedTextRange == nil {
                    self.editor.scrollRangeToVisible(self.editor.selectedRange)
                }
            }
            self.willMove(toParent: nil)
            self.view.removeFromSuperview()
            self.removeFromParent()
            self.onDismiss?()
        }
        let transition: ContainedViewLayoutTransition = animated && !UIAccessibility.isReduceMotionEnabled
            ? .animated(duration: 0.25, curve: .easeInOut) : .immediate
        modal.dismiss(transition: transition, completion: finish)
    }

    @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
        let distance = max(0, recognizer.translation(in: view).y)
        switch recognizer.state {
        case .changed:
            container.transform = CGAffineTransform(translationX: 0, y: distance)
            dim.alpha = 1 - min(1, distance / max(1, view.bounds.height))
        case .ended where distance > view.bounds.height * 0.25 || recognizer.velocity(in: view).y > 1000:
            close()
        case .ended, .cancelled, .failed:
            UIView.animate(springDuration: 0.5, bounce: 0) {
                self.container.transform = .identity
                self.dim.alpha = 1
            }
        default: break
        }
    }
}

extension RichTextAttachmentScreen: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard traitCollection.horizontalSizeClass != .regular, container.isPanGestureEnabled(),
              let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: view)
        return velocity.y > abs(velocity.x)
    }
}
#endif
