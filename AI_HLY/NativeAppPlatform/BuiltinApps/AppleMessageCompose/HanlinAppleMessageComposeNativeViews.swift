#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import HanlinScriptDeviceServices
import SwiftUI
import UIKit

/// Presents the controller made by the original native service. Delegate
/// ownership remains with its presentation object for the complete lifecycle.
struct HanlinAppleMessageComposeNativeView: UIViewControllerRepresentable {
    let presentation: HanlinAppleMessageComposePresentation

    func makeUIViewController(context: Context) -> UIViewController { presentation.viewController }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(presentation: presentation) }

    static func dismantleUIViewController(_ uiViewController: UIViewController, coordinator: Coordinator) {
        coordinator.presentation.invalidate()
    }

    @MainActor
    final class Coordinator {
        let presentation: HanlinAppleMessageComposePresentation
        init(presentation: HanlinAppleMessageComposePresentation) { self.presentation = presentation }
    }
}
#endif
