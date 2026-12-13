#if canImport(UIKit)
import HanlinExtensionContracts
import HanlinLocalization
import HanlinScriptStore
import UIKit
import CoreFoundation

open class HanlinShareViewController: UIViewController {
    private let suppliedConfiguration: HanlinExtensionHostConfiguration?

    /// Override only host policy in an extension's principal-class wrapper.
    open var hostConfiguration: HanlinExtensionHostConfiguration {
        suppliedConfiguration ?? .init()
    }

    public init(configuration: HanlinExtensionHostConfiguration) {
        self.suppliedConfiguration = configuration
        super.init(nibName: nil, bundle: nil)
    }

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        self.suppliedConfiguration = nil
        super.init(nibName: nibName, bundle: bundle)
    }

    public required init?(coder: NSCoder) {
        self.suppliedConfiguration = nil
        super.init(coder: coder)
    }

    private let statusLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private var importTask: Task<Void, Never>?
    private var didBeginImport = false
    private var didFinishRequest = false
    private var isCancellingRequest = false
    private var staging: (HanlinShareInboxStore, UUID)?
    private let importStack = UIStackView()
    private var interactiveController: UIViewController?
    private var isHandlingCommittedBatch = false
    private var cancellationTask: Task<Void, Never>?
    private var committedBatchFailure: (any Error)?

    /// Called only after the existing inbox has durably committed this exact batch.
    /// Return false to preserve ordinary sharing. An interactive override must
    /// await its durable terminal outcome before returning or throwing, and call
    /// completeSharing only after success has committed.
    open func handleCommittedBatch(
        _ batch: HanlinShareBatch, store: HanlinShareInboxStore
    ) async throws -> Bool {
        false
    }

    /// Installs an optional interactive consumer without changing inbox ingestion.
    public final func presentInteractiveContent(_ controller: UIViewController) throws {
        try Task.checkCancellation()
        guard !didFinishRequest, !isCancellingRequest else { throw CancellationError() }
        removeInteractiveContent()
        importStack.isHidden = true
        interactiveController = controller
        addChild(controller)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        controller.didMove(toParent: self)
    }

    /// Complete once, after the consumer has acknowledged its durable result.
    public final func completeSharing(returningItems: [NSExtensionItem]? = nil) {
        guard !didFinishRequest else { return }
        didFinishRequest = true
        doneButton.isEnabled = false
        cancelButton.isEnabled = false
        extensionContext?.completeRequest(returningItems: returningItems)
    }

    public final func cancelSharing() {
        cancelImport()
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        statusLabel.text = String(localized: "Saving shared items…", bundle: HanlinLocalization.bundle)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        doneButton.setTitle(String(localized: "Done", bundle: HanlinLocalization.bundle), for: .normal)
        doneButton.isEnabled = false
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)
        cancelButton.setTitle(String(localized: "Cancel", bundle: HanlinLocalization.bundle), for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelImport), for: .touchUpInside)
        let stack = importStack
        [statusLabel, doneButton, cancelButton].forEach(stack.addArrangedSubview)
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didBeginImport, !didFinishRequest, !isCancellingRequest else { return }
        didBeginImport = true
        importTask = Task { [weak self] in await self?.importItems() }
    }

    @MainActor
    private func importItems() async {
        defer { importTask = nil }
        var didCommitBatch = false
        do {
            try Task.checkCancellation()
            guard !didFinishRequest, !isCancellingRequest else { return }
            guard let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: try hostConfiguration.requireAppGroupIdentifier()
            ) else { throw HanlinShareInboxError.invalidPath }
            let store = try HanlinShareInboxStore(container: hostConfiguration.storageContainer(in: container, createIfNeeded: true))
            let batchID = try store.begin()
            staging = (store, batchID)
            let inputs = extensionContext?.inputItems
                .compactMap { $0 as? NSExtensionItem } ?? []
            let items = try await HanlinShareItemLoader.load(inputs, store: store, batchID: batchID)
            try Task.checkCancellation()
            let batch = try store.commit(batchID, items: items)
            staging = nil
            didCommitBatch = true
            // If MiniApps is already running (e.g. iPad split view), let the
            // host notice the committed batch. Otherwise its next activation
            // scans the same durable store; never open an app via private APIs.
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName("com.hanlin.miniapps.package-ingress" as CFString),
                nil, nil, true)
            isHandlingCommittedBatch = true
            let handled: Bool
            do {
                handled = try await handleCommittedBatch(batch, store: store)
                isHandlingCommittedBatch = false
            } catch {
                isHandlingCommittedBatch = false
                throw error
            }
            try Task.checkCancellation()
            guard !didFinishRequest else { return }
            if handled { return }
            let hasErrors = items.contains { $0.content == .rejected }
            statusLabel.text = hasErrors
                ? String(localized: "Saved for Hanlin with item errors. Open the app to review this batch; no action has run yet.", bundle: HanlinLocalization.bundle)
                : String(localized: "Saved for Hanlin. Open the app to review these items; no action has run yet.", bundle: HanlinLocalization.bundle)
            doneButton.isEnabled = true
            cancelButton.isHidden = true
        } catch is CancellationError {
            discardStaging()
            // The interactive handler has already drained before throwing.
            if !didFinishRequest { cancelImport() }
        } catch {
            discardStaging()
            // A cancellation whose durable outcome failed must reach the host
            // as that failure, even if the user has already dismissed the UI.
            if didCommitBatch { committedBatchFailure = error }
            guard !didFinishRequest, !isCancellingRequest else { return }
            removeInteractiveContent()
            statusLabel.text = didCommitBatch
                ? String(localized: "The shared action could not finish. Cancel and try again.", bundle: HanlinLocalization.bundle)
                : String(localized: "The shared items could not be saved. Cancel and try again.", bundle: HanlinLocalization.bundle)
        }
    }

    @objc private func finish() {
        guard !didFinishRequest, doneButton.isEnabled else { return }
        completeSharing()
    }

    @objc private func cancelImport() {
        guard !didFinishRequest, !isCancellingRequest else { return }
        isCancellingRequest = true
        doneButton.isEnabled = false
        cancelButton.isEnabled = false
        let pending = importTask
        let mustDrain = isHandlingCommittedBatch
        pending?.cancel()
        discardStaging()
        if mustDrain, let pending {
            // Cancellation is a request, not yet the durable terminal outcome.
            // A confirmation that already committed may still completeSharing.
            // Await the handler, then close only if it has not completed first.
            cancellationTask = Task { [weak self] in
                guard let self else { return }
                defer { cancellationTask = nil }
                await pending.value
                finishCancellation()
            }
        } else {
            finishCancellation()
        }
    }

    private func finishCancellation() {
        guard !didFinishRequest else { return }
        didFinishRequest = true
        extensionContext?.cancelRequest(withError: committedBatchFailure ?? CocoaError(.userCancelled))
    }

    private func removeInteractiveContent() {
        if let controller = interactiveController {
            controller.willMove(toParent: nil)
            controller.view.removeFromSuperview()
            controller.removeFromParent()
        }
        interactiveController = nil
        importStack.isHidden = false
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Presenting a preview must not cancel an otherwise active extension.
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            cancelImport()
        }
    }

    private func discardStaging() {
        if let (store, id) = staging { try? store.abort(id) }
        staging = nil
    }
}

#endif
