#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI
import UIKit

/// An anchor in this NativeApp's actual view hierarchy. No global-window lookup or scene registry.
@MainActor
struct HanlinAppleVisionKitNativeAnchor: UIViewControllerRepresentable {
    let changed: @MainActor (UIViewController?) -> Void

    func makeUIViewController(context: Context) -> AnchorController {
        AnchorController(changed: changed)
    }
    func updateUIViewController(_ controller: AnchorController, context: Context) {
        controller.changed = changed
        if controller.viewIfLoaded?.window != nil { changed(controller) }
    }
    static func dismantleUIViewController(_ controller: AnchorController, coordinator: Void) {
        controller.changed(nil)
    }

    final class AnchorController: UIViewController {
        var changed: @MainActor (UIViewController?) -> Void
        init(changed: @escaping @MainActor (UIViewController?) -> Void) {
            self.changed = changed
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { nil }
        override func loadView() {
            view = UIView()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            changed(self)
        }
    }
}

/// A single invocation's UIKit presentation, not a camera/session store.
/// Capture and delegate ownership remain in the original VisionKit service.
@MainActor
final class HanlinAppleVisionKitNativePresentation: NSObject, UIAdaptivePresentationControllerDelegate {
    let nativeController: UIViewController
    let displayedController: UIViewController
    private let controls: HanlinAppleVisionKitControls
    private let liveController: HanlinAppleVisionKitControlsViewController?
    private weak var anchor: UIViewController?
    private var isDismissing = false
    private var didDismiss = false
    private var dismissWaiters: [CheckedContinuation<Void, Never>] = []

    init(controller: UIViewController, controls: HanlinAppleVisionKitControls,
         requireUserAction: @escaping @MainActor () throws -> Void) {
        self.nativeController = controller
        self.controls = controls
        if controls.start != nil {
            let live = HanlinAppleVisionKitControlsViewController(native: controller, controls: controls,
                                                                requireUserAction: requireUserAction)
            liveController = live
            displayedController = live
        } else {
            liveController = nil
            displayedController = controller
        }
        super.init()
    }

    var ownsPresentation: Bool {
        displayedController.presentingViewController != nil || anchor?.presentedViewController === displayedController
    }

    func present(from anchor: UIViewController) async throws {
        guard !didDismiss, self.anchor == nil, anchor.viewIfLoaded?.window != nil,
              anchor.presentedViewController == nil, !anchor.isBeingDismissed else {
            throw HanlinAppleVisionKitRoute.Failure.unavailable
        }
        self.anchor = anchor
        await withCheckedContinuation { continuation in
            anchor.present(displayedController, animated: true) { continuation.resume() }
        }
        guard ownsPresentation, nativeController.viewIfLoaded?.window != nil else {
            throw HanlinAppleVisionKitRoute.Failure.unavailable
        }
        // The document camera retains its original delegate. The live wrapper
        // forwards its own interactive dismissal to the same original Controls.cancel.
        if liveController != nil { displayedController.presentationController?.delegate = self }
    }

    func update(_ snapshot: HanlinAppleVisionKitDataSnapshot) { liveController?.update(snapshot) }
    func cancel() { controls.cancel() }

    func dismiss() async {
        if didDismiss { return }
        if isDismissing {
            await withCheckedContinuation { dismissWaiters.append($0) }
            return
        }
        guard ownsPresentation else { completeDismissal(); return }
        isDismissing = true
        await withCheckedContinuation { continuation in
            dismissWaiters.append(continuation)
            displayedController.dismiss(animated: true) { self.completeDismissal() }
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        controls.cancel()
        completeDismissal()
    }

    private func completeDismissal() {
        guard !didDismiss else { return }
        didDismiss = true
        isDismissing = false
        let waiters = dismissWaiters
        dismissWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}

/// Native controls around the original scanner view; no second capture pipeline or coordinate transform.
@MainActor
private final class HanlinAppleVisionKitControlsViewController: UIViewController {
    private let native: UIViewController
    private let controls: HanlinAppleVisionKitControls
    private let requireUserAction: @MainActor () throws -> Void
    private let startButton = UIButton(type: .system)
    private let stopButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let statusLabel = UILabel()

    init(native: UIViewController, controls: HanlinAppleVisionKitControls,
         requireUserAction: @escaping @MainActor () throws -> Void) {
        self.native = native
        self.controls = controls
        self.requireUserAction = requireUserAction
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        addChild(native)
        native.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(native.view)
        native.didMove(toParent: self)

        startButton.setTitle(text("start"), for: .normal)
        stopButton.setTitle(text("stop"), for: .normal)
        cancelButton.setTitle(text("cancel"), for: .normal)
        startButton.accessibilityIdentifier = "hanlin-visionkit-start"
        stopButton.accessibilityIdentifier = "hanlin-visionkit-stop"
        cancelButton.accessibilityIdentifier = "hanlin-visionkit-cancel"
        startButton.addTarget(self, action: #selector(start), for: .touchUpInside)
        stopButton.addTarget(self, action: #selector(stop), for: .touchUpInside)
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        stopButton.isEnabled = false
        statusLabel.text = text("readyForStart")
        statusLabel.numberOfLines = 2
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.adjustsFontForContentSizeCategory = true
        let buttons = UIStackView(arrangedSubviews: [startButton, stopButton, cancelButton])
        buttons.distribution = .fillEqually
        buttons.spacing = 12
        let footer = UIStackView(arrangedSubviews: [statusLabel, buttons])
        footer.axis = .vertical
        footer.spacing = 8
        footer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(footer)
        NSLayoutConstraint.activate([
            native.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            native.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            native.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            native.view.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -12),
            footer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            footer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            footer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            buttons.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    func update(_ snapshot: HanlinAppleVisionKitDataSnapshot) {
        statusLabel.text = text("recognizedItems") + ": \(snapshot.items.count)"
            + (snapshot.isIncomplete ? " · " + text("omittedItems") + ": \(snapshot.omittedItemCount)" : "")
    }

    @objc private func start() {
        do {
            try requireUserAction()
            guard let start = controls.start else { throw HanlinAppleVisionKitRoute.Failure.unavailable }
            try start()
            startButton.isEnabled = false
            stopButton.isEnabled = true
            statusLabel.text = text("scanning")
        } catch { statusLabel.text = text("operationFailed") }
    }
    @objc private func stop() {
        do {
            try requireUserAction()
            guard let stop = controls.stop else { throw HanlinAppleVisionKitRoute.Failure.unavailable }
            try stop()
            startButton.isEnabled = false
            stopButton.isEnabled = false
            statusLabel.text = text("finishing")
        } catch { statusLabel.text = text("operationFailed") }
    }
    @objc private func cancel() { controls.cancel() }
    private func text(_ key: String) -> String { RuntimeL10n.appleNative("visionKitNative." + key) }
}
#endif
