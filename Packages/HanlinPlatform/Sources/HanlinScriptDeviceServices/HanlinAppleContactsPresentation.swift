import Foundation

/// A route identifies a contact; it never carries Contacts authorization or a
/// contact snapshot. The original store resolves this exact identifier anew.
public struct HanlinAppleContactPresentationRequest: Hashable, Sendable {
    public let identifier: String

    public init(identifier: String) throws {
        let request = HanlinContactOperationRequest(operation: .get, identifier: identifier)
        try request.validate()
        guard identifier.utf8.count <= 4_096,
              !identifier.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw HanlinAppleContactPresentationError.invalidIdentifier
        }
        self.identifier = identifier
    }
}

public enum HanlinAppleContactPresentationError: Error, Equatable, Sendable {
    case invalidIdentifier
    case identifierMismatch
    case missingRequiredKeys
}

#if canImport(Contacts)
import Contacts

extension HanlinAppleContactPresentationRequest {
    func validateNativeContact(_ contact: CNContact, requiredKeys: [CNKeyDescriptor]) throws {
        guard contact.identifier == identifier else {
            throw HanlinAppleContactPresentationError.identifierMismatch
        }
        guard !requiredKeys.isEmpty, contact.areKeysAvailable(requiredKeys) else {
            throw HanlinAppleContactPresentationError.missingRequiredKeys
        }
    }
}
#endif

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import ContactsUI

/// The existing native contact is copied as an immutable native snapshot.
/// This object is not an authorization grant and must be discarded when the
/// owning UI session, foreground state or contact-store snapshot is invalidated.
@MainActor
public final class HanlinAppleContactPresentation {
    public let request: HanlinAppleContactPresentationRequest
    private let contact: CNContact

    public static func requiredKeys() -> [CNKeyDescriptor] {
        [CNContactIdentifierKey as CNKeyDescriptor,
         CNContactViewController.descriptorForRequiredKeys()]
    }

    public init(request: HanlinAppleContactPresentationRequest, contact: CNContact) throws {
        try request.validateNativeContact(contact, requiredKeys: Self.requiredKeys())
        guard let snapshot = contact.copy() as? CNContact else {
            throw HanlinAppleContactPresentationError.missingRequiredKeys
        }
        try request.validateNativeContact(snapshot, requiredKeys: Self.requiredKeys())
        self.request = request
        self.contact = snapshot
    }

    public func makeViewController() -> CNContactViewController {
        let controller = CNContactViewController(for: contact)
        controller.allowsEditing = false
        controller.allowsActions = false
        controller.shouldShowLinkedContacts = false
        return controller
    }
}
#endif
