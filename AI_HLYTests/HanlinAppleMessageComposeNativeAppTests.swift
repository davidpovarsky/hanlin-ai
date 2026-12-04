#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Exercises original NativeAppSession/route/Host authority. Lifecycle closures
/// observe admission and cancellation; no MessageUI controller is substituted,
/// presented or used to submit a message.
@MainActor
@Suite("MessageUI original NativeApp continuation")
struct HanlinAppleMessageComposeNativeAppTests {
    private func make(
        route: NativeAppRoute? = nil,
        preparation: @escaping HanlinAppleMessageComposeController.Preparation,
        availability: @escaping HanlinAppleMessageComposeController.CapabilitiesProvider = {
            .init(canSendMail: true, canSendText: true, canSendSubject: true, canSendAttachments: true)
        }
    ) throws -> (NativeAppSession, HanlinAppleMessageComposeController) {
        let session = NativeAppSession(appID: HanlinAppleMessageComposeRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleMessageComposeController(context: .init(session: session),
            preparation: preparation, capabilities: availability)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    @Test func routeRoundTripPreservesTheOriginalImmutableDraft() throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail,
            recipients: ["person@example.com"], subject: "שלום", body: "Review before sending", isHTML: false)
        let route = try HanlinAppleMessageComposeRoute.route(request: request)
        #expect(route.appID == "hanlin.apple.message-compose" && route.screen == "compose")
        #expect(try HanlinAppleMessageComposeRoute.request(from: route) == request)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
    }

    @Test(arguments: ["context", "userGesturePresent", "fileURL", "appSessionID"])
    func serializedRouteFieldsCannotSupplyAuthority(_ field: String) throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail)
        let route = NativeAppRoute(appID: HanlinAppleMessageComposeRoute.appID,
            screen: HanlinAppleMessageComposeRoute.screen,
            payload: .dictionary(["requestJSON": try request.encodedJSON(), field: "untrusted"]))
        #expect(throws: HanlinAppleMessageComposeRoute.Failure.invalidRoute) {
            try HanlinAppleMessageComposeRoute.request(from: route)
        }
    }

    @Test func aCapabilityQueryCannotMasqueradeAsACompositionRoute() throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .capabilities)
        #expect(throws: HanlinAppleMessageComposeRoute.Failure.invalidRoute) {
            try HanlinAppleMessageComposeRoute.route(request: request)
        }
    }

    @Test func openingAndRefreshingNeverPreparesOrPresentsAMessage() async throws {
        var calls = 0; var observations = 0
        let (_, controller) = try make(preparation: { _, _ in
            calls += 1
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        }, availability: {
            observations += 1
            return .init(canSendMail: false, canSendText: false, canSendSubject: false, canSendAttachments: false)
        })
        controller.open()
        controller.refreshAvailability()
        await controller.waitForCurrentOperation()
        #expect(observations == 2 && calls == 0)
        #expect(controller.presentation == nil && controller.lastReceipt == nil)
        #expect(!controller.canCompose)
    }

    @Test func explicitButtonAdmitsOnlyOnePreparationAtATime() async throws {
        let gate = MessageComposeNativeAppSuspension()
        var calls = 0
        let (_, controller) = try make(preparation: { request, inputs in
            calls += 1
            #expect(request.operation == .prepareMail && inputs.isEmpty)
            await gate.value()
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        })
        controller.open()
        controller.compose()
        await gate.waitUntilStarted()
        controller.compose()
        #expect(calls == 1 && controller.isWorking)
        gate.finish()
        await controller.waitForCurrentOperation()
        #expect(calls == 1 && !controller.isWorking && controller.presentation == nil)
    }

    @Test(arguments: ["hidden", "background", "inactive"])
    func noninteractiveSceneCannotPrepare(_ state: String) async throws {
        var calls = 0
        let (_, controller) = try make(preparation: { _, _ in
            calls += 1
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        })
        controller.open()
        controller.presentationChanged(visible: state != "hidden", foreground: state != "background",
                                       active: state == "hidden")
        controller.compose()
        await controller.waitForCurrentOperation()
        #expect(calls == 0 && controller.presentation == nil)
    }

    @Test func backgroundCancelsPreparationAndForegroundDoesNotReplayIt() async throws {
        let gate = MessageComposeNativeAppSuspension()
        var calls = 0; var observedCancellation = false
        let (_, controller) = try make(preparation: { _, _ in
            calls += 1
            await gate.value()
            observedCancellation = Task.isCancelled
            try Task.checkCancellation()
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        })
        controller.open(); controller.compose(); await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(observedCancellation && controller.presentation == nil && controller.lastReceipt == nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open()
        await controller.waitForCurrentOperation()
        #expect(calls == 1 && controller.presentation == nil)
    }

    @Test func originalSessionClosureCancelsTheTrackedPreparation() async throws {
        let gate = MessageComposeNativeAppSuspension()
        var observedCancellation = false
        let (session, controller) = try make(preparation: { _, _ in
            await gate.value()
            observedCancellation = Task.isCancelled
            try Task.checkCancellation()
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        })
        controller.open(); controller.compose(); await gate.waitUntilStarted()
        session.close()
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(observedCancellation && controller.presentation == nil && !controller.canInteract)
        #expect(throws: HanlinAppleMessageComposeRoute.Failure.invalidSession) {
            try HanlinAppleMessageComposeController(context: .init(session: session))
        }
    }

    @Test func attachmentMetadataAloneDoesNotResolveAnyFile() async throws {
        let attachment = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "report.pdf",
            typeIdentifier: "com.adobe.pdf")
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [attachment])
        var calls = 0
        let (_, controller) = try make(route: HanlinAppleMessageComposeRoute.route(request: request),
            preparation: { _, _ in
                calls += 1
                throw HanlinAppleMessageComposeRoute.Failure.unavailable
            })
        controller.open(); controller.compose(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && controller.missingAttachmentCount == 1)
        #expect(controller.selectedFileNames.isEmpty && controller.presentation == nil)
    }

    @Test func backgroundDropsCurrentNativeAttachmentSelection() throws {
        let attachment = try HanlinAppleMessageComposeAttachment(inputIndex: 0, fileName: "report.pdf",
            typeIdentifier: "com.adobe.pdf")
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail, attachments: [attachment])
        let (_, controller) = try make(route: HanlinAppleMessageComposeRoute.route(request: request),
            preparation: { _, _ in throw HanlinAppleMessageComposeRoute.Failure.unavailable })
        controller.open()
        // This test observes selection lifecycle only; this URL is never read.
        controller.selectAttachment(URL(fileURLWithPath: "/test-owned-selection/report.pdf"), inputIndex: 0)
        #expect(controller.missingAttachmentCount == 0 && controller.selectedFileNames[0] == "report.pdf")
        controller.presentationChanged(visible: true, foreground: false, active: false)
        #expect(controller.missingAttachmentCount == 1 && controller.selectedFileNames.isEmpty)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open()
        #expect(!controller.canCompose)
    }

    @Test func initialDraftChannelCannotBeReplacedByTheGenericChooser() throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMessage, body: "Exact draft")
        let (_, controller) = try make(route: HanlinAppleMessageComposeRoute.route(request: request),
            preparation: { _, _ in throw HanlinAppleMessageComposeRoute.Failure.unavailable })
        controller.open(); controller.chooseChannel(.mail)
        #expect(controller.request == request)
    }

    @Test func genericChooserDoesNotPrepareAnything() async throws {
        var calls = 0
        let (_, controller) = try make(preparation: { _, _ in
            calls += 1
            throw HanlinAppleMessageComposeRoute.Failure.unavailable
        })
        controller.open(); controller.chooseChannel(.message)
        await controller.waitForCurrentOperation()
        #expect(controller.request.operation == .prepareMessage && calls == 0)
    }

    @Test func originalHostRejectsHeadlessPreparationBeforeNativeAvailabilityOrFileRead() async throws {
        let request = try HanlinAppleMessageComposeRequest(operation: .prepareMail)
        await #expect(throws: HanlinHostServiceError.self) {
            try await HanlinSystemServicesBroker().prepareMessageComposition(request, context: .forAgent())
        }
    }

    @Test func catalogKeepsPassiveDiscoveryAndForegroundPreparationDistinct() {
        let descriptors = HanlinAppleCapabilityCatalog.messageComposeDescriptors
        #expect(Set(descriptors.map(\.operationID)) == [
            "message_compose.capabilities", "message_compose.prepare_mail", "message_compose.prepare_message"])
        #expect(descriptors.first(where: { $0.operationID == "message_compose.capabilities" })?.requiresForeground == false)
        for entry in descriptors where entry.operationID != "message_compose.capabilities" {
            #expect(entry.requiresForeground && entry.allowedContexts == ["mainApplication"])
            #expect(entry.sideEffect == "presentUI")
            #expect(!entry.mayRequestSystemPermission)
        }
    }

    @Test func originalRegistrationDeclaresTheActualNativeUserActionAndFileRead() {
        let descriptor = HanlinAppleMessageComposeRegistration().descriptor
        #expect(descriptor.capabilities.first(where: { $0.id.rawValue == "message_compose" })?.risk == .write)
        #expect(descriptor.capabilities.first(where: { $0.id.rawValue == "files" })?.risk == .sensitiveRead)
        #expect(HanlinAppleMessageComposeNativeAppModule().manifest.areAssistantToolsEnabledByDefault == false)
    }
}

@MainActor
private final class MessageComposeNativeAppSuspension {
    private var continuation: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?

    func value() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            started?.resume(); started = nil
        }
    }

    func waitUntilStarted() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func finish() {
        continuation?.resume(); continuation = nil
    }
}
#endif
