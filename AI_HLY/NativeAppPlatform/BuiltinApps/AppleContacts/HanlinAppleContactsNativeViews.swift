#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Contacts
import ContactsUI
import Foundation
import HanlinScriptDeviceServices
import SwiftUI
import UIKit

/// A thin adapter around Apple's real viewer. No alternate contact view model,
/// store, permission flow or navigation registry is created here.
@MainActor
struct HanlinAppleContactNativeView: UIViewControllerRepresentable {
    let presentation: HanlinAppleContactPresentation

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = UINavigationController(rootViewController: presentation.makeViewController())
        controller.setNavigationBarHidden(true, animated: false)
        context.coordinator.presentationID = ObjectIdentifier(presentation)
        return controller
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {
        guard context.coordinator.presentationID != ObjectIdentifier(presentation) else { return }
        controller.setViewControllers([presentation.makeViewController()], animated: false)
        context.coordinator.presentationID = ObjectIdentifier(presentation)
    }

    static func dismantleUIViewController(_ controller: UINavigationController, coordinator: Coordinator) {
        controller.setViewControllers([], animated: false)
        coordinator.presentationID = nil
    }

    @MainActor
    final class Coordinator {
        var presentationID: ObjectIdentifier?
    }
}

@MainActor
struct HanlinAppleContactPicker: UIViewControllerRepresentable {
    /// Nil means the original picker was cancelled, never denied permission.
    let selection: @MainActor (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(selection: selection) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let controller = CNContactPickerViewController()
        controller.delegate = context.coordinator
        controller.predicateForSelectionOfContact = NSPredicate(value: true)
        return controller
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: CNContactPickerViewController, coordinator: Coordinator) {
        controller.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency CNContactPickerDelegate {
        private let selection: @MainActor (String?) -> Void
        init(selection: @escaping @MainActor (String?) -> Void) { self.selection = selection }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            selection(contact.identifier)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            selection(nil)
        }
    }
}
#endif
