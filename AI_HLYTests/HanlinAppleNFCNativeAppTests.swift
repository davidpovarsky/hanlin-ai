#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original NativeAppSession/route/controller lifecycle cases. The operation
/// closures observe admission and return explicitly labelled DTO fixtures;
/// they never create a replacement NFC reader or claim physical tag execution.
@MainActor
@Suite("NFC original NativeApp continuation")
struct HanlinAppleNFCNativeAppTests {
    private static let message = HanlinAppleNFCMessage(records: [
        .init(typeNameFormat: 5, typeBase64: "", identifierBase64: "AP8=", payloadBase64: "AAH/gA==")
    ])

    private func make(route: NativeAppRoute? = nil,
                      capabilities: @escaping HanlinAppleNFCController.CapabilitiesProvider = {
                          .init(platformSupported: true, readingAvailable: true, usageDescriptionPresent: true)
                      }, operation: @escaping HanlinAppleNFCController.Operation)
        throws -> (NativeAppSession, HanlinAppleNFCController) {
        let session = NativeAppSession(appID: HanlinAppleNFCRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleNFCController(context: .init(session: session),
            capabilities: capabilities, operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    private static func receipt(operation: HanlinAppleNFCOperation,
                                termination: HanlinAppleNFCTermination = .completed) -> HanlinAppleNFCResult {
        .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSinceReferenceDate: 10.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 11.625),
            sessionBegan: true, sessionBecameActive: true, nativeInvalidationObserved: true,
            writeState: operation == .writeNDEF ? .succeeded : .notSubmitted,
            writeCallbackObserved: operation == .writeNDEF,
            nativeStatusRawValue: 2, capacityBytes: 1_024, tagAvailable: true,
            message: operation == .readNDEF ? message : nil, nativeMessageLength: 16,
            nativeError: termination == .nativeFailure ? .init(domain: "NFC-lifecycle-fixture", code: 7) : nil,
            nativeInvalidationError: .init(domain: "NFC-lifecycle-fixture", code: 200))
    }

    @Test(arguments: [HanlinAppleNFCOperation.readNDEF, .writeNDEF])
    func routePreservesExactOriginalRequestAndNoAuthority(_ operation: HanlinAppleNFCOperation) throws {
        let request = HanlinAppleNFCRequest(operation: operation, timeoutSeconds: 0.125,
            alertMessage: "סריקת תג", message: operation == .writeNDEF ? Self.message : nil)
        let route = try HanlinAppleNFCRoute.route(request: request)
        #expect(route.appID == "hanlin.apple.nfc" && route.screen == "ndef")
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        #expect(try HanlinAppleNFCRoute.request(from: route) == request)
    }

    @Test(arguments: ["context", "canPresentUI", "userGesturePresent", "appSessionID", "filePath"])
    func routeCannotSupplySerializedAuthority(_ key: String) throws {
        let json = try HanlinAppleNFCRequest(operation: .readNDEF).encodedJSON()
        let route = NativeAppRoute(appID: HanlinAppleNFCRoute.appID, screen: HanlinAppleNFCRoute.screen,
            payload: .dictionary(["requestJSON": json, key: "untrusted"]))
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidRoute) {
            try HanlinAppleNFCRoute.request(from: route)
        }
    }

    @Test(arguments: [false, true])
    func wrongRouteIdentityIsRejected(_ wrongApp: Bool) {
        let route = NativeAppRoute(appID: wrongApp ? "another.app" : HanlinAppleNFCRoute.appID,
            screen: wrongApp ? HanlinAppleNFCRoute.screen : "another",
            payload: .dictionary(["requestJSON": #"{"operation":"read_ndef"}"#]))
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidRoute) {
            try HanlinAppleNFCRoute.request(from: route)
        }
    }

    @Test func passiveCapabilitiesCannotBecomeAnInteractiveRoute() {
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidRoute) {
            try HanlinAppleNFCRoute.route(request: .init(operation: .capabilities))
        }
    }

    @Test(arguments: [
        #"{"operation":"read_ndef","canPresentUI":true}"#,
        #"{"operation":"write_ndef","message":{"records":[]}}"#,
        #"{"operation":"read_ndef","timeoutSeconds":null}"#,
        #"{"operation":"write_ndef","writeLock":true}"#
    ])
    func routeUsesOriginalStrictNativeValidation(_ json: String) {
        let route = NativeAppRoute(appID: HanlinAppleNFCRoute.appID, screen: HanlinAppleNFCRoute.screen,
            payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidRoute) {
            try HanlinAppleNFCRoute.request(from: route)
        }
    }

    @Test(arguments: ["missing", "closed", "wrongApp"])
    func invalidOriginalSessionCannotConstructTheController(_ defect: String) {
        let session = NativeAppSession(appID: defect == "wrongApp" ? "another.app" : HanlinAppleNFCRoute.appID,
                                       presentationStyle: .fullScreen)
        if defect == "closed" { session.close() }
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidSession) {
            try HanlinAppleNFCController(context: .init(session: defect == "missing" ? nil : session))
        }
    }

    @Test func anotherOriginalPlatformSessionCannotBeBorrowed() {
        let session = NativeAppSession(appID: HanlinAppleNFCRoute.appID, presentationStyle: .fullScreen)
        let platform = NativeAppPlatformServices.default(appID: HanlinAppleNFCRoute.appID,
            modelContext: nil, openURL: nil, capabilityRegistry: .shared, sessionID: UUID())
        #expect(throws: HanlinAppleNFCRoute.Failure.invalidSession) {
            try HanlinAppleNFCController(context: .init(session: session, platform: platform))
        }
    }

    @Test func openingRefreshingAndForegroundNeverStartOrReplayNFC() async throws {
        var calls = 0; var observations = 0
        let (_, controller) = try make(capabilities: {
            observations += 1
            return .init(platformSupported: true, readingAvailable: true, usageDescriptionPresent: true)
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.refreshAvailability()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(observations == 2 && calls == 0 && controller.lastReceipt == nil)
    }

    @Test(arguments: ["platform", "reader", "usage"])
    func unavailableNativeFactsBlockTheExplicitButton(_ missing: String) async throws {
        var calls = 0
        let (_, controller) = try make(capabilities: {
            .init(platformSupported: missing != "platform", readingAvailable: missing != "reader",
                  usageDescriptionPresent: missing != "usage")
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.begin(); await controller.waitForCurrentOperation()
        #expect(!controller.canStart && calls == 0)
    }

    @Test(arguments: ["hidden", "background", "inactive"])
    func aNewOperationRequiresTheOriginalActiveVisibleScene(_ state: String) async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open()
        controller.presentationChanged(visible: state != "hidden", foreground: state != "background",
                                       active: state != "inactive")
        controller.begin(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.canStart)
    }

    @Test func explicitActionAdmitsOneCallAndJoinsIt() async throws {
        let gate = NFCNativeAppSuspension(); var calls = 0
        let (_, controller) = try make(operation: { request, presentation in
            calls += 1; try presentation.requireCurrent()
            await gate.value()
            try presentation.requireCurrent()
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        controller.begin()
        #expect(calls == 1 && controller.isWorking)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && !controller.isWorking && controller.lastReceipt?.termination == .completed)
    }

    @Test func mutableCallerContextCannotChangeTheSealedInitialWrite() async throws {
        let original = HanlinAppleNFCRequest(operation: .writeNDEF, message: Self.message)
        let route = try HanlinAppleNFCRoute.route(request: original)
        let session = NativeAppSession(appID: HanlinAppleNFCRoute.appID, presentationStyle: .fullScreen,
                                       initialRoute: route)
        var context = NativeAppContext(session: session)
        var observed: HanlinAppleNFCRequest?
        let controller = try HanlinAppleNFCController(context: context,
            capabilities: { .init(platformSupported: true, readingAvailable: true, usageDescriptionPresent: true) },
            operation: { request, _ in observed = request; return Self.receipt(operation: request.operation) })
        context.initialRoute = try HanlinAppleNFCRoute.route(request: .init(operation: .readNDEF))
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); controller.begin(); await controller.waitForCurrentOperation()
        #expect(observed == original && controller.request == original && controller.hasInitialRequest)
    }

    @Test func foregroundInactiveNativeSheetKeepsItsOriginalOperation() async throws {
        let gate = NFCNativeAppSuspension(); var admittedAfterInactive = false
        let (_, controller) = try make(operation: { request, presentation in
            try presentation.requireCurrent(); await gate.value()
            try presentation.requireCurrent()
            admittedAfterInactive = !Task.isCancelled
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(admittedAfterInactive && controller.lastReceipt?.termination == .completed)
        #expect(controller.lastReceipt?.contextError == nil)
    }

    @Test func backgroundCancelsAndReturningForegroundDoesNotReplay() async throws {
        let gate = NFCNativeAppSuspension(); var calls = 0; var cancelled = false
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; await gate.value(); cancelled = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancelled && controller.lastReceipt?.message == nil && controller.lastReceipt?.contextError != nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && controller.lastReceipt?.message == nil)
    }

    @Test func originalSessionClosureCancelsButRetainsReturnedWriteObservation() async throws {
        let gate = NFCNativeAppSuspension(); var cancelled = false
        let route = try HanlinAppleNFCRoute.route(request: .init(operation: .writeNDEF, message: Self.message))
        let (session, controller) = try make(route: route, operation: { request, _ in
            await gate.value(); cancelled = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        session.close(); gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancelled && !controller.canInteract)
        #expect(controller.lastReceipt?.termination == .cancelled)
        #expect(controller.lastReceipt?.writeState == .succeeded && controller.lastReceipt?.writeCallbackObserved == true)
        #expect(controller.lastReceipt?.contextError != nil && controller.lastReceipt?.automaticRetryAllowed == false)
    }

    @Test(arguments: [HanlinAppleNFCTermination.completed, .cancelled, .timedOut, .nativeFailure])
    func cancelAfterSubmissionPreservesEveryFirstTerminalCause(_ cause: HanlinAppleNFCTermination) async throws {
        let gate = NFCNativeAppSuspension()
        let expected = Self.receipt(operation: .writeNDEF, termination: cause)
        let route = try HanlinAppleNFCRoute.route(request: .init(operation: .writeNDEF, message: Self.message))
        let (_, controller) = try make(route: route, operation: { _, _ in await gate.value(); return expected })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        controller.cancelCurrentOperation()
        gate.finish(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.lastReceipt)
        #expect(receipt.termination == expected.termination && receipt.writeState == expected.writeState)
        #expect(receipt.writeCallbackObserved == expected.writeCallbackObserved)
        #expect(receipt.nativeError == expected.nativeError && receipt.nativeInvalidationError == expected.nativeInvalidationError)
        #expect(receipt.startedAt == expected.startedAt && receipt.finishedAt == expected.finishedAt)
        #expect(receipt.contextError != nil && !receipt.automaticRetryAllowed)
    }

    @Test(arguments: ["hidden", "background", "closed"])
    func completedReadCannotBeDisclosedAfterOriginalContextEnds(_ change: String) async throws {
        let (session, controller) = try make(operation: { request, _ in Self.receipt(operation: request.operation) })
        controller.open(); controller.begin(); await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt?.message == Self.message)
        if change == "closed" { session.close() }
        else {
            controller.presentationChanged(visible: change != "hidden", foreground: change != "background", active: false)
        }
        let receipt = try #require(controller.lastReceipt)
        #expect(receipt.message == nil && receipt.nativeMessageLength == nil && receipt.capacityBytes == nil)
        #expect(receipt.tagAvailable == nil && receipt.nativeStatusRawValue == nil)
        #expect(receipt.termination == .completed && receipt.contextError != nil)
    }

    @Test func returnedReadAfterExplicitCancellationIsRedactedWithoutLosingReceipt() async throws {
        let gate = NFCNativeAppSuspension()
        let (_, controller) = try make(operation: { request, _ in
            await gate.value(); return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(); await gate.waitUntilStarted()
        controller.cancelCurrentOperation(); gate.finish(); await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt?.message == nil && controller.lastReceipt?.contextError != nil)
        #expect(controller.lastReceipt?.termination == .completed)
    }

    @Test func mismatchedReturnedOperationIsNotPresentedAsTheRequestedTagResult() async throws {
        let (_, controller) = try make(operation: { _, _ in Self.receipt(operation: .writeNDEF) })
        controller.open(); controller.begin(); await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt == nil && controller.errorMessage != nil)
    }

    @Test func registrationUsesOriginalWriteCapabilityAndNoAutomaticAssistantTools() {
        let registration = HanlinAppleNFCRegistration().descriptor
        #expect(registration.capabilities.count == 1)
        #expect(registration.capabilities.first?.id.rawValue == "nfc")
        #expect(registration.capabilities.first?.risk == .write)
        #expect(registration.capabilities.first?.requiresSystemAuthorization == true)
        #expect(HanlinAppleNFCNativeAppModule().manifest.areAssistantToolsEnabledByDefault == false)
    }
}

@MainActor
private final class NFCNativeAppSuspension {
    private var continuation: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    func value() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation; started?.resume(); started = nil
        }
    }
    func waitUntilStarted() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func finish() { continuation?.resume(); continuation = nil }
}
#endif
