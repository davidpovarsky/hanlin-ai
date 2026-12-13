#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// These fixtures observe the original NativeAppSession/controller boundaries.
/// Returned NFC DTOs are explicitly authored receipt fixtures, not physical tag
/// results. No reader, manager, permission prompt or replacement NFC engine exists.
@MainActor
@Suite("NFC presentation restoration without operation replay")
struct HanlinAppleNFCPresentationRestorationTests {
    private static let message = HanlinAppleNFCMessage(records: [
        .init(typeNameFormat: 5, typeBase64: "", identifierBase64: "AP8=", payloadBase64: "AAH/gA==")
    ])

    private static var available: HanlinAppleNFCCapabilities {
        .init(platformSupported: true, readingAvailable: true, usageDescriptionPresent: true)
    }

    private func make(route: NativeAppRoute? = nil,
                      capabilities: @escaping HanlinAppleNFCController.CapabilitiesProvider,
                      operation: @escaping HanlinAppleNFCController.Operation)
        throws -> (NativeAppSession, HanlinAppleNFCController) {
        let session = NativeAppSession(appID: HanlinAppleNFCRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleNFCController(context: .init(session: session),
            capabilities: capabilities, operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    private static func receipt(operation: HanlinAppleNFCOperation,
                                termination: HanlinAppleNFCTermination = .completed,
                                writeState: HanlinAppleNFCWriteState = .notSubmitted,
                                invalidationObserved: Bool = true) -> HanlinAppleNFCResult {
        .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSinceReferenceDate: 12.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 13.875),
            sessionBegan: true, sessionBecameActive: true,
            nativeInvalidationObserved: invalidationObserved, writeState: writeState,
            writeCallbackObserved: writeState == .succeeded || writeState == .failedOutcomeUnknown,
            nativeStatusRawValue: 2, capacityBytes: 2_048, tagAvailable: true,
            message: operation == .readNDEF ? message : nil, nativeMessageLength: 16,
            nativeError: writeState == .failedOutcomeUnknown
                ? .init(domain: "NFC-restoration-fixture", code: 7) : nil,
            nativeInvalidationError: .init(domain: "NFC-restoration-fixture", code: 200))
    }

    @Test(arguments: [false, true])
    func foregroundRestorationReadsOnceWithoutReopeningOrReplaying(_ passesThroughInactive: Bool) throws {
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        defer { session.close() }
        controller.open()
        #expect(observations == 1 && controller.canStart)
        controller.presentationChanged(visible: true, foreground: false, active: false)
        #expect(controller.capabilities == nil && !controller.canStart)
        if passesThroughInactive {
            controller.presentationChanged(visible: true, foreground: true, active: false)
            #expect(observations == 1 && controller.capabilities == nil)
        }
        // Same entry point as the real View's scenePhase change, without open().
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && controller.canStart)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && calls == 0 && controller.lastReceipt == nil)
    }

    @Test(arguments: ["visible", "hidden", "closed"])
    func restorationWaitsForCancelledCleanupAndRequiresCurrentView(_ state: String) async throws {
        let gate = NFCRestorationSuspension()
        var observations = 0; var calls = 0; var cancellationObserved = false
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, presentation in
            calls += 1; try presentation.requireCurrent()
            await gate.value()
            cancellationObserved = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin()
        #expect(observations == 1 && controller.isWorking && controller.capabilities == nil)
        if state == "hidden" {
            controller.presentationChanged(visible: false, foreground: true, active: true)
        } else if state == "closed" {
            session.close(); controller.cancel()
        }
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancellationObserved && !controller.isWorking && observations == 1)
        // The actual View's isWorking-false callback executes in its own context.
        controller.operationDidJoin()
        #expect(observations == (state == "visible" ? 2 : 1))
        #expect(controller.canStart == (state == "visible"))
        #expect(calls == 1 && controller.lastReceipt?.termination == .cancelled)
        #expect(controller.lastReceipt?.message == nil && controller.lastReceipt?.contextError != nil)
    }

    @Test(arguments: [false, true])
    func restorationAfterCleanupReadsThroughTheActualLifecycle(_ passesThroughInactive: Bool) async throws {
        let gate = NFCRestorationSuspension()
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; await gate.value()
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        controller.operationDidJoin()
        #expect(observations == 1 && controller.capabilities == nil)
        if passesThroughInactive {
            controller.presentationChanged(visible: true, foreground: true, active: false)
            controller.operationDidJoin()
            #expect(observations == 1 && !controller.canStart)
        }
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && controller.canStart && calls == 1)
        controller.operationDidJoin()
        #expect(observations == 2 && controller.lastReceipt?.message == nil)
    }

    @Test
    func inactiveNativeSheetAndSuccessfulCompletionDoNotObserveAgain() async throws {
        let gate = NFCRestorationSuspension()
        var observations = 0; var calls = 0; var admittedAfterInactive = false
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, presentation in
            calls += 1; try presentation.requireCurrent(); await gate.value()
            try presentation.requireCurrent()
            admittedAfterInactive = !Task.isCancelled
            return Self.receipt(operation: request.operation)
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        controller.operationDidJoin()
        #expect(admittedAfterInactive && observations == 1 && calls == 1)
        #expect(controller.lastReceipt?.termination == .completed && controller.lastReceipt?.contextError == nil)
        #expect(controller.lastReceipt?.message == Self.message)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin()
        #expect(observations == 1 && controller.canStart && calls == 1)
    }

    @Test
    func foregroundExplicitCancellationDoesNotCreateAnExtraObservation() async throws {
        let gate = NFCRestorationSuspension()
        var observations = 0; var calls = 0; var cancellationObserved = false
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; await gate.value(); cancellationObserved = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        controller.cancelCurrentOperation()
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancellationObserved && observations == 1 && controller.canStart)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 1 && calls == 1 && controller.lastReceipt?.contextError != nil)
        #expect(controller.lastReceipt?.message == nil)
    }

    @Test(arguments: [false, true])
    func passiveFailurePreservesOperationErrorAndDoesNotLoop(_ passiveReadFails: Bool) async throws {
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            if observations == 2 && passiveReadFails { throw HanlinAppleNFCError.unavailable }
            return Self.available
        }, operation: { _, _ in
            calls += 1; throw HanlinAppleNFCError.invalidRequest("restoration fixture")
        })
        defer { session.close() }
        controller.open(); controller.begin(); await controller.waitForCurrentOperation()
        let originalError = try #require(controller.errorMessage)
        #expect(observations == 1 && calls == 1)
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && controller.errorMessage == originalError)
        #expect(controller.canStart == !passiveReadFails)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && controller.errorMessage == originalError && calls == 1)
        controller.refreshAvailability()
        #expect(observations == 3 && controller.canStart && controller.errorMessage == nil)
    }

    @Test
    func manualRefreshConsumesPendingObservationWithoutReplaying() throws {
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        defer { session.close() }
        controller.open()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: false)
        #expect(observations == 1 && controller.capabilities == nil)
        // Preserve the original explicit refresh's foreground-inactive admission.
        controller.refreshAvailability()
        #expect(observations == 2 && controller.capabilities != nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin()
        #expect(observations == 2 && calls == 0 && controller.canStart)
    }

    @Test(arguments: [HanlinAppleNFCWriteState.submittedOutcomeUnknown, .succeeded, .failedOutcomeUnknown])
    func lateWriteAndCleanupFactsSurvivePassiveRestoration(_ writeState: HanlinAppleNFCWriteState) async throws {
        let gate = NFCRestorationSuspension()
        let route = try HanlinAppleNFCRoute.route(request: .init(operation: .writeNDEF, message: Self.message))
        let nativeReceipt = Self.receipt(operation: .writeNDEF, termination: .cancelled,
            writeState: writeState, invalidationObserved: false)
        var observations = 0; var calls = 0
        let (session, controller) = try make(route: route, capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { _, _ in calls += 1; await gate.value(); return nativeReceipt })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        gate.finish(); await controller.waitForCurrentOperation()
        let beforePassiveRead = try #require(controller.lastReceipt)
        controller.operationDidJoin()
        let afterPassiveRead = try #require(controller.lastReceipt)
        #expect(beforePassiveRead == afterPassiveRead)
        #expect(afterPassiveRead.termination == nativeReceipt.termination)
        #expect(afterPassiveRead.writeState == nativeReceipt.writeState)
        #expect(afterPassiveRead.writeCallbackObserved == nativeReceipt.writeCallbackObserved)
        #expect(afterPassiveRead.nativeError == nativeReceipt.nativeError)
        #expect(afterPassiveRead.nativeInvalidationError == nativeReceipt.nativeInvalidationError)
        #expect(!afterPassiveRead.nativeInvalidationObserved && !afterPassiveRead.automaticRetryAllowed)
        #expect(afterPassiveRead.contextError != nil && observations == 2 && calls == 1 && controller.canStart)
    }

    @Test(arguments: [false, true])
    func readDataCannotReappearAfterRestoringAvailability(_ finishesAfterInvalidation: Bool) async throws {
        let gate = NFCRestorationSuspension()
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; await gate.value(); return Self.receipt(operation: request.operation)
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.begin(); try await gate.waitUntilStarted()
        if !finishesAfterInvalidation {
            gate.finish(); await controller.waitForCurrentOperation()
            #expect(controller.lastReceipt?.message == Self.message)
        }
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        if finishesAfterInvalidation { gate.finish(); await controller.waitForCurrentOperation() }
        controller.operationDidJoin()
        let result = try #require(controller.lastReceipt)
        #expect(result.message == nil && result.nativeMessageLength == nil)
        #expect(result.nativeStatusRawValue == nil && result.capacityBytes == nil && result.tagAvailable == nil)
        #expect(result.contextError != nil && result.termination == .completed)
        #expect(observations == 2 && calls == 1 && controller.canStart && !result.automaticRetryAllowed)
    }

    @Test(arguments: ["hidden", "closed"])
    func pendingReadCannotReviveHiddenOrClosedPresentation(_ state: String) throws {
        var observations = 0; var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1; return Self.available
        }, operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        defer { session.close() }
        controller.open()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        if state == "closed" { session.close(); controller.cancel() }
        controller.presentationChanged(visible: state != "hidden", foreground: true, active: true)
        controller.operationDidJoin(); controller.refreshAvailability()
        #expect(observations == 1 && calls == 0 && controller.capabilities == nil && !controller.canStart)
    }
}

/// Holds only the test operation's explicit continuation. Entry waiting is
/// bounded and cancellation-aware, so a missing begin/invoke fails the test.
@MainActor
private final class NFCRestorationSuspension {
    private var continuation: CheckedContinuation<Void, Never>?

    func value() async {
        await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilStarted() async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while continuation == nil && clock.now < deadline {
            try Task.checkCancellation()
            await Task.yield()
        }
        try #require(continuation != nil, "The original operation did not reach the fixture within five seconds")
    }

    func finish() {
        let waiting = continuation
        continuation = nil
        waiting?.resume()
    }
}
#endif
