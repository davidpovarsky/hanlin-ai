#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ContactsUI)
import Contacts
import ContactsUI
import Foundation
import Testing
@testable import HanlinScriptDeviceServices

#if canImport(AI_Hanlin)
import HanlinPlatformContracts
@testable import AI_Hanlin
#endif

/// Native objects only. These cases neither fetch nor mutate the user's store.
@MainActor
@Suite("Apple Contacts native verified-item presentation")
struct HanlinAppleContactsPresentationTests {
    @Test(arguments: ["", " ", "\n", "contact\0suffix", String(repeating: "x", count: 4_097)])
    func invalidIdentityCannotPreparePresentation(_ identifier: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleContactPresentationRequest(identifier: identifier)
        }
    }

    @Test func opaqueIdentityRemainsExact() throws {
        let identifier = "native-contact-id/ABPerson:opaque"
        let request = try HanlinAppleContactPresentationRequest(identifier: identifier)
        #expect(request.identifier == identifier)
        #expect(request == (try HanlinAppleContactPresentationRequest(identifier: identifier)))
    }

    @Test func similarlyNamedContactsCannotReplaceExactIdentity() throws {
        let first = CNMutableContact()
        first.givenName = "Example"; first.familyName = "Contact"
        let second = CNMutableContact()
        second.givenName = first.givenName; second.familyName = first.familyName
        #expect(first.identifier != second.identifier)
        let request = try HanlinAppleContactPresentationRequest(identifier: first.identifier)
        #expect(throws: HanlinAppleContactPresentationError.identifierMismatch) {
            try HanlinAppleContactPresentation(request: request, contact: second)
        }
    }

    @Test func missingFetchedKeysCannotClaimVerifiedContact() throws {
        let contact = CNMutableContact()
        let request = try HanlinAppleContactPresentationRequest(identifier: contact.identifier)
        #expect(throws: HanlinAppleContactPresentationError.missingRequiredKeys) {
            try request.validateNativeContact(contact, requiredKeys: [])
        }
    }

    @Test func nativeViewerPreservesIdentityAndReadOnlySnapshot() async throws {
        let contact = CNMutableContact()
        contact.givenName = "Before"
        let request = try HanlinAppleContactPresentationRequest(identifier: contact.identifier)
        #expect(contact.areKeysAvailable(HanlinAppleContactPresentation.requiredKeys()))
        let presentation = try HanlinAppleContactPresentation(request: request, contact: contact)
        contact.givenName = "After"
        let native = presentation.makeViewController()
        #expect(native.contact.identifier == request.identifier)
        #expect(native.contact.givenName == "Before")
        #expect(!native.allowsEditing && !native.allowsActions && !native.shouldShowLinkedContacts)

        // Exercise the real native serialization boundary from an actor-owned
        // mutable fixture, preserving the original viewer assertions above.
        let owner = ContactsNativeSnapshotFixture()
        let transferred = try await owner.snapshot()
        let expectedIdentifier = await owner.identifier
        await owner.rename()
        #expect(transferred.identifier == expectedIdentifier)
        #expect(transferred.givenName == "Before")
        #expect(!(transferred is CNMutableContact))
        #expect(transferred.areKeysAvailable(HanlinAppleContactPresentation.requiredKeys()))
        let transferredRequest = try HanlinAppleContactPresentationRequest(identifier: expectedIdentifier)
        let transferredViewer = try HanlinAppleContactPresentation(request: transferredRequest, contact: transferred)
        #expect(transferredViewer.makeViewController().contact.identifier == expectedIdentifier)
    }

    @Test(arguments: [CNAuthorizationStatus.authorized, .limited])
    func existingStoreAccessCanBeUsedWithoutPrompt(_ status: CNAuthorizationStatus) throws {
        try HanlinAppleContactsService.requireNativePresentationAuthorization(status)
    }

    @Test(arguments: [CNAuthorizationStatus.notDetermined, .denied, .restricted])
    func missingStoreAccessNeverBecomesAnImplicitPermissionRequest(_ status: CNAuthorizationStatus) {
        #expect(throws: HanlinAppleDeviceServiceError.denied(.contacts)) {
            try HanlinAppleContactsService.requireNativePresentationAuthorization(status)
        }
    }

    @Test func cancellationPrecedesStoreReadAndAuthorization() async throws {
        let service = HanlinAppleContactsService()
        let request = try HanlinAppleContactPresentationRequest(identifier: "cancelled-contact-id")
        let task = Task<Void, Error> {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await service.contactForNativePresentation(
                request, keysToFetch: HanlinAppleContactPresentation.requiredKeys())
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

private actor ContactsNativeSnapshotFixture {
    private let contact: CNMutableContact
    var identifier: String { contact.identifier }

    init() {
        let contact = CNMutableContact()
        contact.givenName = "Before"
        self.contact = contact
    }

    func snapshot() throws -> sending CNContact {
        let data = try HanlinAppleContactPresentationTransfer.archive(contact)
        return try HanlinAppleContactPresentationTransfer.restore(data)
    }

    func rename() { contact.givenName = "After" }
}

#if canImport(AI_Hanlin)
@MainActor
@Suite("Original Contacts NativeApp session and access lifecycle")
struct HanlinAppleContactsNativeAppTests {
    private func make(
        route: NativeAppRoute? = nil,
        read: @escaping HanlinAppleContactsController.ReadOperation,
        access: @escaping HanlinAppleContactsController.AccessOperation = {
            throw HanlinAppleContactsRoute.Failure.invalidResponse
        },
        status: @escaping HanlinAppleContactsController.StatusProvider
    ) throws -> (NativeAppSession, HanlinAppleContactsController) {
        let session = NativeAppSession(appID: HanlinAppleContactsRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleContactsController(context: .init(session: session),
            read: read, requestAccess: access, status: status)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    @Test(arguments: ["operation", "authorizationStatus", "sessionID", "url"])
    func contactRoutesCannotCarryCallerAuthority(_ extra: String) {
        let route = NativeAppRoute(appID: HanlinAppleContactsRoute.appID,
            screen: HanlinAppleContactsRoute.screen,
            payload: .dictionary(["identifier": "exact-contact", extra: "untrusted"]))
        #expect(throws: HanlinAppleContactsRoute.Failure.invalidRoute) {
            try HanlinAppleContactsRoute.request(from: route)
        }
    }

    @Test func openingAccessScreenDoesNotPromptOrReadContacts() async throws {
        var reads = 0; var prompts = 0
        let (_, controller) = try make(route: HanlinAppleContactsRoute.accessRoute(), read: { _ in
            reads += 1
            throw HanlinAppleContactsRoute.Failure.invalidResponse
        }, access: {
            prompts += 1
            return .init(operation: .requestAccess, authorizationStatus: "limited")
        }, status: { "notDetermined" })
        controller.open(); await controller.waitForCurrentOperation()
        controller.refresh(); await controller.waitForCurrentOperation()
        #expect(reads == 0 && prompts == 0)
        #expect(controller.authorizationStatus == "notDetermined")
        #expect(controller.presentation == nil && controller.errorMessage == nil)
    }

    @Test func exactRouteReadsOriginalIdentityWithoutPermissionReplay() async throws {
        let contact = CNMutableContact()
        contact.givenName = "Example"
        var identifiers: [String] = []; var prompts = 0
        let route = try HanlinAppleContactsRoute.route(identifier: contact.identifier)
        let (_, controller) = try make(route: route, read: { request in
            identifiers.append(request.identifier)
            return try .init(request: request, contact: contact)
        }, access: {
            prompts += 1
            return .init(operation: .requestAccess, authorizationStatus: "authorized")
        }, status: { "authorized" })
        controller.open(); await controller.waitForCurrentOperation()
        #expect(identifiers == [contact.identifier] && prompts == 0)
        #expect(controller.presentation?.request.identifier == contact.identifier)
        #expect(controller.lastAccessRequestStatus == nil)
    }

    @Test func revokedAccessDuringReadWithholdsNativeView() async throws {
        let contact = CNMutableContact()
        let request = try HanlinAppleContactPresentationRequest(identifier: contact.identifier)
        let suspended = ContactsNativeAppSuspension<HanlinAppleContactPresentation>()
        var status = "limited"; var prompts = 0
        let (_, controller) = try make(route: HanlinAppleContactsRoute.route(identifier: contact.identifier),
            read: { _ in await suspended.value() },
            access: {
                prompts += 1
                return .init(operation: .requestAccess, authorizationStatus: "authorized")
            }, status: { status })
        controller.open(); await suspended.waitUntilStarted()
        status = "denied"
        suspended.finish(try .init(request: request, contact: contact))
        await controller.waitForCurrentOperation()
        #expect(controller.presentation == nil && controller.authorizationStatus == "denied")
        #expect(controller.errorMessage != nil && prompts == 0)
    }

    @Test func closedOriginalSessionCannotReceiveLateContact() async throws {
        let contact = CNMutableContact()
        let request = try HanlinAppleContactPresentationRequest(identifier: contact.identifier)
        let suspended = ContactsNativeAppSuspension<HanlinAppleContactPresentation>()
        let (session, controller) = try make(
            route: HanlinAppleContactsRoute.route(identifier: contact.identifier),
            read: { _ in await suspended.value() }, status: { "authorized" })
        controller.open(); await suspended.waitUntilStarted()
        session.close()
        suspended.finish(try .init(request: request, contact: contact))
        await controller.waitForCurrentOperation()
        #expect(controller.presentation == nil && controller.authorizationStatus == nil)
        #expect(!controller.canInteract)
        #expect(throws: HanlinAppleContactsRoute.Failure.invalidSession) {
            try HanlinAppleContactsController(context: .init(session: session))
        }
    }

    @Test func backgroundAndStoreChangeDiscardSnapshotBeforeRefetch() async throws {
        let contact = CNMutableContact()
        contact.givenName = "Before"
        var reads = 0
        let (_, controller) = try make(
            route: HanlinAppleContactsRoute.route(identifier: contact.identifier),
            read: { request in
                reads += 1
                return try .init(request: request, contact: contact)
            }, status: { "authorized" })
        controller.open(); await controller.waitForCurrentOperation()
        #expect(controller.presentation != nil && reads == 1)
        controller.presentationChanged(visible: true, foreground: false, active: false)
        #expect(controller.presentation == nil && controller.authorizationStatus == nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(controller.presentation != nil && reads == 2)
        contact.givenName = "After"
        controller.storeDidChange()
        #expect(controller.presentation == nil)
        await controller.waitForCurrentOperation()
        #expect(controller.presentation?.makeViewController().contact.givenName == "After")
        #expect(reads == 3)
    }

    @Test func emptyLimitedAccessCallbackCanStillRevokeAccess() async throws {
        let contact = CNMutableContact()
        var status = "limited"; var reads = 0
        let (_, controller) = try make(
            route: HanlinAppleContactsRoute.route(identifier: contact.identifier),
            read: { request in
                reads += 1
                return try .init(request: request, contact: contact)
            }, status: { status })
        controller.open(); await controller.waitForCurrentOperation()
        #expect(controller.presentation != nil)
        status = "denied"
        controller.limitedAccessPickerDidDismiss(newlyAvailableIdentifiers: [])
        await controller.waitForCurrentOperation()
        #expect(controller.presentation == nil && controller.authorizationStatus == "denied")
        #expect(reads == 1)
    }

    @Test func pickerSelectionDoesNotCreatePersistentStoreAccess() async throws {
        var reads = 0
        let (_, controller) = try make(read: { _ in
            reads += 1
            throw HanlinAppleContactsRoute.Failure.invalidResponse
        }, status: { "denied" })
        controller.open()
        controller.selectFromPicker(identifier: CNMutableContact().identifier)
        await controller.waitForCurrentOperation()
        #expect(reads == 0 && controller.presentation == nil)
        #expect(controller.authorizationStatus == "denied")
    }

    @Test func similarlyNamedPreparedRecordCannotSatisfyAnotherRoute() async throws {
        let expected = CNMutableContact(); expected.givenName = "Same"
        let other = CNMutableContact(); other.givenName = "Same"
        let wrong = try HanlinAppleContactPresentation(
            request: .init(identifier: other.identifier), contact: other)
        let (_, controller) = try make(
            route: HanlinAppleContactsRoute.route(identifier: expected.identifier),
            read: { _ in wrong }, status: { "authorized" })
        controller.open(); await controller.waitForCurrentOperation()
        #expect(controller.presentation == nil && controller.errorMessage != nil)
        #expect(controller.selected?.identifier == expected.identifier)
    }

    @Test func inactivePermissionDialogKeepsOneExplicitRequestAndRefreshesOnReturn() async throws {
        let contact = CNMutableContact()
        let suspended = ContactsNativeAppSuspension<HanlinContactOperationResult>()
        var status = "notDetermined"; var prompts = 0; var reads = 0
        let (_, controller) = try make(
            route: HanlinAppleContactsRoute.route(identifier: contact.identifier),
            read: { request in
                reads += 1
                return try .init(request: request, contact: contact)
            }, access: {
                prompts += 1
                return await suspended.value()
            }, status: { status })
        controller.open()
        controller.requestAccess(); await suspended.waitUntilStarted()
        controller.requestAccess()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        status = "limited"
        suspended.finish(.init(operation: .requestAccess, authorizationStatus: "limited"))
        await controller.waitForCurrentOperation()
        #expect(prompts == 1 && reads == 0)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(prompts == 1 && reads == 1 && controller.presentation != nil)
    }

    @Test func cancelledPermissionCompletionRetainsReceiptWithoutReplay() async throws {
        let suspended = ContactsNativeAppSuspension<HanlinContactOperationResult>()
        var status = "notDetermined"; var prompts = 0
        let (_, controller) = try make(read: { _ in
            throw HanlinAppleContactsRoute.Failure.invalidResponse
        }, access: {
            prompts += 1
            return await suspended.value()
        }, status: { status })
        controller.open(); controller.requestAccess(); await suspended.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        status = "limited"
        suspended.finish(.init(operation: .requestAccess, authorizationStatus: "limited"))
        await controller.waitForCurrentOperation()
        #expect(controller.lastAccessRequestStatus == "limited")
        #expect(controller.presentation == nil && controller.authorizationStatus == nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(controller.authorizationStatus == "limited" && prompts == 1)
    }

    @Test func nativeHostRejectsHeadlessPresentationBeforeStoreRead() async throws {
        let request = try HanlinAppleContactPresentationRequest(identifier: "headless-contact")
        await #expect(throws: HanlinHostServiceError.self) {
            try await HanlinSystemServicesBroker().prepareContactPresentation(request, context: .forAgent())
        }
    }
}

@MainActor
private final class ContactsNativeAppSuspension<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?
    private var started: CheckedContinuation<Void, Never>?

    func value() async -> Value {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            started?.resume(); started = nil
        }
    }

    func waitUntilStarted() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func finish(_ value: Value) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
#endif
#endif
