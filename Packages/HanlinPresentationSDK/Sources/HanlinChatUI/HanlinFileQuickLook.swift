#if canImport(UIKit)
import SwiftUI
import UIKit
import QuickLook

/// Hanlin's original native document preview, shared by the product and SDK lab.
/// The host supplies an authorized local file and localized dismissal label.
/// Quick Look owns rendering and sharing; no document bytes or copies are retained here.
public struct HanlinFileQuickLook: UIViewControllerRepresentable {
    private let file: URL
    private let closeLabel: String
    private let closeAccessibilityIdentifier: String
    @Environment(\.dismiss) private var dismiss

    public init(file: URL, closeLabel: String,
                closeAccessibilityIdentifier: String = "hanlin-file-quicklook-close") {
        self.file = file
        self.closeLabel = closeLabel
        self.closeAccessibilityIdentifier = closeAccessibilityIdentifier
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(file: file, onDone: { dismiss() })
    }

    public func makeUIViewController(context: Context) -> UINavigationController {
        let preview = QLPreviewController()
        preview.dataSource = context.coordinator
        let done = UIBarButtonItem(image: UIImage(systemName: "xmark"), style: .plain,
                                   target: context.coordinator, action: #selector(Coordinator.close))
        done.tintColor = .label
        done.accessibilityLabel = closeLabel
        done.accessibilityIdentifier = closeAccessibilityIdentifier
        preview.navigationItem.leftBarButtonItem = done
        let controller = UINavigationController(rootViewController: preview)
        controller.modalPresentationStyle = .fullScreen
        return controller
    }

    public func updateUIViewController(_ controller: UINavigationController, context: Context) {
        guard let preview = controller.viewControllers.first as? QLPreviewController else { return }
        preview.navigationItem.leftBarButtonItem?.accessibilityLabel = closeLabel
        preview.navigationItem.leftBarButtonItem?.accessibilityIdentifier = closeAccessibilityIdentifier
        guard context.coordinator.file != file else { return }
        context.coordinator.update(file: file)
        preview.reloadData()
    }

    public static func dismantleUIViewController(_ controller: UINavigationController, coordinator: Coordinator) {
        coordinator.endAccess()
    }

    @MainActor
    public final class Coordinator: NSObject, QLPreviewControllerDataSource {
        fileprivate private(set) var file: URL
        private let onDone: () -> Void
        private var ownsSecurityScope: Bool

        fileprivate init(file: URL, onDone: @escaping () -> Void) {
            self.file = file
            self.onDone = onDone
            self.ownsSecurityScope = file.isFileURL && file.startAccessingSecurityScopedResource()
        }

        fileprivate func update(file: URL) {
            endAccess()
            self.file = file
            ownsSecurityScope = file.isFileURL && file.startAccessingSecurityScopedResource()
        }

        fileprivate func endAccess() {
            guard ownsSecurityScope else { return }
            file.stopAccessingSecurityScopedResource()
            ownsSecurityScope = false
        }

        deinit {
            if ownsSecurityScope { file.stopAccessingSecurityScopedResource() }
        }

        @objc fileprivate func close() { onDone() }
        public func numberOfPreviewItems(in controller: QLPreviewController) -> Int { file.isFileURL ? 1 : 0 }
        public func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            file as NSURL
        }
    }
}
#endif
