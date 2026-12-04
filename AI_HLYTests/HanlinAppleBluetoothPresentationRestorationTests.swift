#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Exercises the original controller, session and native DTOs. The injected
/// closures observe lifecycle and cancellation only; no native manager, scan,
/// authorization prompt, accessory connection or replacement engine is created.
@MainActor
@Suite("Bluetooth passive presentation restoration")
struct HanlinAppleBluetoothPresentationRestorationTests {
    private static let peripheralID = "6D279616-86D2-4CD9-B44A-E86D9B6171B3"

    private static func capabilities(
        _ authorization: HanlinAppleBluetoothAuthorization = .allowedAlways
    ) -> HanlinAppleBluetoothCapabilities {
        .init(frameworkAvailable: true, authorization: authorization,
              nativeAuthorizationRawValue: nil, usageDescriptionPresent: true)
    }

    private static func request(_ operation: HanlinAppleBluetoothOperation) -> HanlinAppleBluetoothRequest {
        switch operation {
        case .requestAuthorization, .capabilities:
            return .init(operation: operation)
        case .scan:
            return .init(operation: operation, timeoutSeconds: 0.125,
                         serviceUUIDs: ["180F"], maximumResults: 2)
        case .discover:
            return .init(operation: operation, peripheralID: peripheralID, serviceUUIDs: ["180F"])
        case .readCharacteristic, .observeCharacteristic:
            return .init(operation: operation, peripheralID: peripheralID,
                         serviceUUID: "180F", characteristicUUID: "2A19")
        case .writeCharacteristic:
            return .init(operation: operation, peripheralID: peripheralID,
                         serviceUUID: "180F", characteristicUUID: "2A19", valueBase64: "AAH/")
        }
    }

    private static func receipt(
        _ operation: HanlinAppleBluetoothOperation,
        termination: HanlinAppleBluetoothTermination = .completed,
        writeState: HanlinAppleBluetoothWriteState = .acknowledged
    ) -> HanlinAppleBluetoothResult {
        let connected = ![HanlinAppleBluetoothOperation.capabilities, .requestAuthorization, .scan].contains(operation)
        let writing = operation == .writeCharacteristic
        let reading = operation == .readCharacteristic || operation == .observeCharacteristic
        return .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSinceReferenceDate: 10.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 11.625),
            managerCreated: true, authorization: .allowedAlways, managerState: .poweredOn,
            peripheralID: connected ? peripheralID : nil,
            connectionRequested: connected, connectionEstablished: connected,
            disconnectRequested: connected, disconnectObserved: connected,
            scanStarted: operation == .scan, scanStopped: operation == .scan,
            notificationEnableRequested: operation == .observeCharacteristic,
            notificationEnabled: operation == .observeCharacteristic,
            notificationDisableRequested: operation == .observeCharacteristic,
            notificationDisableObserved: operation == .observeCharacteristic,
            values: reading ? [.init(sequence: 1,
                receivedAt: Date(timeIntervalSinceReferenceDate: 10.125),
                valueBase64: "AP8=", byteCount: 2)] : [],
            writeState: writing ? writeState : .notSubmitted,
            writeCallbackObserved: writing && writeState == .acknowledged,
            writeByteCount: writing ? 3 : nil, nativeMaximumWriteBytes: writing ? 20 : nil,
            nativeError: termination == .nativeFailure
                ? .init(domain: "Bluetooth-restoration-fixture", code: "9223372036854775807") : nil)
    }

    private func make(
        route: NativeAppRoute? = nil,
        capabilities: @escaping HanlinAppleBluetoothNativeAppController.CapabilitiesProvider,
        operation: @escaping HanlinAppleBluetoothNativeAppController.Operation
    ) throws -> (NativeAppSession, HanlinAppleBluetoothNativeAppController) {
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleBluetoothNativeAppController(
            context: .init(session: session), capabilities: capabilities, operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    @Test(arguments: [false, true])
    func foregroundRestorationRefreshesWithoutReopeningOrReplaying(_ throughInactive: Bool) async throws {
        var observations = 0
        var calls = 0
        var authorization = HanlinAppleBluetoothAuthorization.notDetermined
        let initial = Self.request(.scan)
        let route = try HanlinAppleBluetoothRoute.route(request: initial)
        let (_, controller) = try make(route: route, capabilities: {
            try Task.checkCancellation()
            observations += 1
            return Self.capabilities(authorization)
        }, operation: { request, _ in calls += 1; return Self.receipt(request.operation) })
        controller.open()
        #expect(observations == 1 && controller.canRun(.requestAuthorization))
        controller.presentationChanged(visible: true, foreground: false, active: false)
        #expect(controller.capabilities == nil)
        authorization = .allowedAlways
        if throughInactive {
            controller.presentationChanged(visible: true, foreground: true, active: false)
            #expect(observations == 1 && controller.capabilities == nil)
        }
        // Same synchronous entry point used by the actual scenePhase callback.
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(observations == 2 && controller.canRun(.scan))
        #expect(calls == 0 && controller.lastReceipt == nil && controller.initialRequest == initial)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && calls == 0)
    }

    @Test(arguments: ["visible", "hidden", "closed"])
    func restorationWaitsForCancelledCleanupAndRequiresCurrentView(_ context: String) async throws {
        let gate = BluetoothRestorationSuspension()
        var observations = 0
        var cancelledReads = 0
        var calls = 0
        var nativeSawCancellation = false
        let (session, controller) = try make(capabilities: {
            if Task.isCancelled { cancelledReads += 1 }
            try Task.checkCancellation()
            observations += 1
            return Self.capabilities()
        }, operation: { request, nativeContext in
            try nativeContext.requireCurrent()
            calls += 1
            await gate.value()
            nativeSawCancellation = Task.isCancelled
            return Self.receipt(request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(request: Self.request(.readCharacteristic))
        try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin()
        #expect(controller.isWorking && observations == 1 && controller.capabilities == nil)
        if context == "hidden" {
            controller.presentationChanged(visible: false, foreground: true, active: true)
        } else if context == "closed" { session.close() }
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(nativeSawCancellation && !controller.isWorking && cancelledReads == 0)
        #expect(observations == 1 && controller.capabilities == nil)
        // Models the actual View's isWorking false callback, outside the
        // cancelled operation task, after its cleanup continuation has joined.
        controller.operationDidJoin()
        #expect(observations == (context == "visible" ? 2 : 1))
        #expect(controller.canRun(.scan) == (context == "visible"))
        let result = try #require(controller.lastReceipt)
        #expect(result.termination == .cancelled && result.contextError != nil)
        #expect(result.peripheralID == nil && result.values.isEmpty && calls == 1)
        controller.operationDidJoin()
        #expect(observations == (context == "visible" ? 2 : 1) && calls == 1)
    }

    @Test
    func explicitCancellationRefreshesOnlyFromTheJoinedPresentation() async throws {
        let gate = BluetoothRestorationSuspension()
        var observations = 0
        var cancelledReads = 0
        var calls = 0
        let (_, controller) = try make(capabilities: {
            if Task.isCancelled { cancelledReads += 1 }
            try Task.checkCancellation()
            observations += 1
            return Self.capabilities()
        }, operation: { request, _ in
            calls += 1; await gate.value()
            return Self.receipt(request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        try await gate.waitUntilStarted()
        controller.cancelCurrentOperation()
        controller.operationDidJoin()
        #expect(observations == 1 && controller.isWorking)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(observations == 1 && cancelledReads == 0 && !controller.isWorking)
        controller.operationDidJoin()
        #expect(observations == 2 && controller.canRun(.scan) && calls == 1)
        #expect(controller.lastReceipt?.contextError != nil)
    }

    @Test
    func successfulAuthorizationStillRefreshesBeforeOriginalWaitReturns() async throws {
        var authorization = HanlinAppleBluetoothAuthorization.notDetermined
        var observations = 0
        var calls: [HanlinAppleBluetoothOperation] = []
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities(authorization)
        }, operation: { request, nativeContext in
            try nativeContext.requireCurrent()
            calls.append(request.operation); authorization = .allowedAlways
            return Self.receipt(request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        await controller.waitForCurrentOperation()
        #expect(calls.isEmpty && observations == 1)
        controller.requestAuthorization()
        await controller.waitForCurrentOperation()
        // Do not require a View callback for the original noncancelled contract.
        #expect(calls == [.requestAuthorization] && observations == 2)
        #expect(controller.capabilities?.authorization == .allowedAlways && controller.canRun(.scan))
        controller.operationDidJoin()
        #expect(observations == 2)
    }

    @Test
    func inactiveNativeSheetRetainsTheCallAndSuccessfulCompletionRefresh() async throws {
        let gate = BluetoothRestorationSuspension()
        var observations = 0
        var authorization = HanlinAppleBluetoothAuthorization.notDetermined
        var calls = 0
        var remainedCurrent = false
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities(authorization)
        }, operation: { request, nativeContext in
            calls += 1; try nativeContext.requireCurrent()
            await gate.value()
            try nativeContext.requireCurrent(); remainedCurrent = !Task.isCancelled
            authorization = .allowedAlways
            return Self.receipt(request.operation)
        })
        controller.open(); controller.requestAuthorization()
        try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        controller.operationDidJoin()
        #expect(controller.isWorking && observations == 1)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(remainedCurrent && observations == 2 && calls == 1)
        #expect(controller.capabilities?.authorization == .allowedAlways && !controller.canInteract)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 2 && calls == 1 && controller.canRun(.scan))
        #expect(controller.lastReceipt?.contextError == nil)
    }

    @Test(arguments: [false, true])
    func passiveRestorationPreservesTheOperationErrorAndDoesNotLoop(_ readFails: Bool) async throws {
        var observations = 0
        var shouldFail = false
        var calls = 0
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            if shouldFail { throw HanlinAppleBluetoothError.authorizationRequired }
            return Self.capabilities()
        }, operation: { _, _ in
            calls += 1; throw HanlinAppleBluetoothError.authorizationDenied
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        await controller.waitForCurrentOperation()
        let originalError = try #require(controller.errorMessage)
        #expect(observations == 2 && calls == 1 && controller.lastReceipt == nil)
        shouldFail = readFails
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 3 && controller.errorMessage == originalError)
        #expect((controller.capabilities == nil) == readFails)
        controller.operationDidJoin()
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(observations == 3 && calls == 1 && controller.errorMessage == originalError)
    }

    @Test
    func manualRefreshConsumesThePendingJoinedObservation() async throws {
        let gate = BluetoothRestorationSuspension()
        var observations = 0
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities()
        }, operation: { request, _ in
            await gate.value()
            return Self.receipt(request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        try await gate.waitUntilStarted()
        controller.cancelCurrentOperation(); gate.finish()
        await controller.waitForCurrentOperation()
        #expect(observations == 1)
        controller.refreshAvailability()
        #expect(observations == 2 && controller.canRun(.scan))
        controller.operationDidJoin()
        #expect(observations == 2)
    }

    @Test(arguments: [HanlinAppleBluetoothWriteState.submittedOutcomeUnknown, .acknowledged, .failedOutcomeUnknown])
    func passiveRefreshCannotRewriteLateNativeWriteAndCleanupFacts(
        _ writeState: HanlinAppleBluetoothWriteState
    ) async throws {
        let gate = BluetoothRestorationSuspension()
        var observations = 0
        var calls = 0
        let expected = Self.receipt(.writeCharacteristic, termination: .nativeFailure, writeState: writeState)
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities()
        }, operation: { _, _ in calls += 1; await gate.value(); return expected })
        controller.open(); controller.begin(request: Self.request(.writeCharacteristic))
        try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        gate.finish(); await controller.waitForCurrentOperation()
        let before = try #require(controller.lastReceipt)
        let contextMessage = try #require(controller.errorMessage)
        controller.operationDidJoin()
        let after = try #require(controller.lastReceipt)
        #expect(observations == 2 && calls == 1 && controller.canRun(.scan))
        #expect(after == before && after.termination == expected.termination)
        #expect(after.writeState == writeState && after.writeCallbackObserved == expected.writeCallbackObserved)
        #expect(after.writeByteCount == 3 && after.nativeMaximumWriteBytes == 20)
        #expect(after.connectionRequested && after.connectionEstablished)
        #expect(after.disconnectRequested && after.disconnectObserved)
        #expect(after.nativeError == expected.nativeError && after.disconnectError == expected.disconnectError)
        #expect(after.startedAt == expected.startedAt && after.finishedAt == expected.finishedAt)
        #expect(after.peripheralID == nil && after.contextError != nil && !after.automaticRetryAllowed)
        #expect(controller.errorMessage == contextMessage)
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.readCharacteristic, .observeCharacteristic])
    func completedReadStaysRedactedAfterForegroundRefresh(_ operation: HanlinAppleBluetoothOperation) async throws {
        var observations = 0
        var calls = 0
        let (_, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities()
        }, operation: { request, _ in calls += 1; return Self.receipt(request.operation) })
        controller.open(); controller.begin(request: Self.request(operation))
        await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt?.values.count == 1 && observations == 2)
        controller.presentationChanged(visible: true, foreground: false, active: false)
        let redacted = try #require(controller.lastReceipt)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        let restored = try #require(controller.lastReceipt)
        #expect(restored == redacted && restored.values.isEmpty && restored.peripheralID == nil)
        #expect(restored.contextError != nil && restored.termination == .completed)
        #expect(restored.notificationDisableObserved == (operation == .observeCharacteristic))
        #expect(observations == 3 && calls == 1)
    }

    @Test(arguments: ["hidden", "closed"])
    func pendingPassiveReadCannotRestartAHiddenOrClosedPresentation(_ context: String) throws {
        var observations = 0
        var calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); observations += 1
            return Self.capabilities()
        }, operation: { request, _ in calls += 1; return Self.receipt(request.operation) })
        controller.open()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        if context == "closed" { session.close() }
        controller.presentationChanged(visible: context != "hidden", foreground: true, active: true)
        controller.operationDidJoin()
        #expect(observations == 1 && calls == 0 && controller.capabilities == nil)
        #expect(!controller.canInteract)
    }
}

@MainActor
private final class BluetoothRestorationSuspension {
    private var continuation: CheckedContinuation<Void, Never>?

    func value() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func waitUntilStarted() async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while continuation == nil && clock.now < deadline {
            try Task.checkCancellation()
            await Task.yield()
        }
        try Task.checkCancellation()
        try #require(continuation != nil,
                     "Original Bluetooth invocation did not reach fixture entry before the deadline.")
    }

    func finish() { continuation?.resume(); continuation = nil }
}
#endif
