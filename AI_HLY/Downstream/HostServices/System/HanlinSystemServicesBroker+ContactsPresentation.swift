#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Contacts
import ContactsUI
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// Native presentation reuses the same Contacts service and original Host
    /// authority. Neither a route nor a picker callback creates a permission.
    @MainActor
    public func prepareContactPresentation(
        _ request: HanlinAppleContactPresentationRequest,
        context: HanlinHostCallContext
    ) async throws -> HanlinAppleContactPresentation {
        try Task.checkCancellation()
        try requireCapability("contacts", in: context)
        try requireAppleOperation("contacts.get", context: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext(
                "Contact presentation requires the original visible UI context.")
        }
        let contact = try await contactsService.contactForNativePresentation(
            request, keysToFetch: HanlinAppleContactPresentation.requiredKeys())
        try Task.checkCancellation()
        try requireCapability("contacts", in: context)
        try requireAppleOperation("contacts.get", context: context)
        return try HanlinAppleContactPresentation(request: request, contact: contact)
    }
}
#endif
