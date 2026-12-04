#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreBluetooth)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original Host admission and receipt projection. Synthetic DTOs are labelled
/// fixtures, not accessory observations. No case scans, connects, writes, or
/// requests a permission prompt. Positive admission cases deliberately require
/// the original global descriptor membership; its absence must fail this suite.
@MainActor
@Suite("Bluetooth original Host admission and retained receipts")
struct HanlinAppleBluetoothHostTests {
    private func context(allowsAPI: Bool = true, operationIDs: Set<String>? = nil,
                         canPresentUI: Bool = true) throws -> HanlinHostCallContext {
        .init(subject: .provider(try HanlinProviderInstanceID(validating: "bluetooth-host-tests")),
            origin: .assistantModel, appID: nil, installedPackageID: nil,
            appSessionID: try HanlinAppSessionID(validating: "11111111-1111-4111-8111-111111111111"),
            runtimeSessionID: try HanlinRuntimeSessionID(validating: "22222222-2222-4222-8222-222222222222"),
            effectiveCapabilities: ["bluetooth"], storageScope: .system,
            runtimeWorkspaceIdentifier: "bluetooth-host-tests",
            userGesturePresent: false, canPresentUI: canPresentUI,
            allowsAppleAPI: allowsAPI, appleOperationIDs: operationIDs)
    }

    private func requireOriginalDescriptor(_ operation: HanlinAppleBluetoothOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
            "Original global Bluetooth descriptor registration is required; no local test catalog.")
        #expect(descriptor.operationID == operation.operationID)
    }

    @Test(arguments: HanlinAppleBluetoothOperation.allCases)
    func originalAPIDenialPrecedesNativeEntry(_ operation: HanlinAppleBluetoothOperation) throws {
        let broker = HanlinSystemServicesBroker()
        do {
            try broker.requireBluetoothAuthority(operation: operation, context: context(allowsAPI: false))
            Issue.record("Denied Apple API context was admitted.")
        } catch HanlinHostServiceError.capabilityNotGranted(let denied) {
            #expect(denied == operation.operationID)
        }
    }

    @Test(arguments: HanlinAppleBluetoothOperation.allCases.filter { $0 != .capabilities })
    func aDifferentAllowedOperationDoesNotAuthorizeAnAction(_ operation: HanlinAppleBluetoothOperation) throws {
        let broker = HanlinSystemServicesBroker()
        do {
            try broker.requireBluetoothAuthority(operation: operation,
                context: context(operationIDs: ["bluetooth.capabilities"]))
            Issue.record("A passive operation grant authorized an active operation.")
        } catch HanlinHostServiceError.capabilityNotGranted(let denied) {
            #expect(denied == operation.operationID)
        }
    }

    @Test func cancelledHostTaskIsRejectedBeforeCatalogOrNativeWork() async throws {
        let broker = HanlinSystemServicesBroker(), context = try context()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                try broker.requireBluetoothAuthority(operation: .capabilities, context: context)
                return false
            } catch is CancellationError { return true }
            catch { return false }
        }
        let cancelled = await task.value
        #expect(cancelled)
    }

    @Test func passiveCapabilitiesNeedNoVisiblePresentationOrManager() throws {
        try requireOriginalDescriptor(.capabilities)
        let result = try HanlinSystemServicesBroker().bluetoothCapabilities(context: context(canPresentUI: false))
        #expect(!result.managerCreated)
        #expect(!result.hardwareStateObserved)
        #expect(result.requiresExplicitAuthorizationRequest)
        #expect(result.supportedWriteMode == "with_response")
    }

    @Test(arguments: HanlinAppleBluetoothOperation.allCases.filter { $0 != .capabilities })
    func activeOperationsRequireOriginalVisiblePresentation(_ operation: HanlinAppleBluetoothOperation) throws {
        try requireOriginalDescriptor(operation)
        do {
            try HanlinSystemServicesBroker().requireBluetoothAuthority(
                operation: operation, context: context(canPresentUI: false))
            Issue.record("Headless context was admitted to a Bluetooth action.")
        } catch HanlinHostServiceError.invalidCallerContext { }
    }

    @Test func passiveRequestCannotEnterInteractiveExecutor() async throws {
        var called = false
        let native = HanlinAppleBluetoothContext(requireCurrent: { called = true })
        do {
            _ = try await HanlinSystemServicesBroker().executeBluetooth(.init(operation: .capabilities),
                nativeContext: native, context: context())
            Issue.record("Passive request entered the interactive executor.")
        } catch HanlinHostServiceError.invalidRequest { }
        #expect(!called)
    }

    @Test func invalidScanIsRejectedBeforeOriginalContextOrNativeManager() async throws {
        var called = false
        let native = HanlinAppleBluetoothContext(requireCurrent: { called = true })
        do {
            _ = try await HanlinSystemServicesBroker().executeBluetooth(
                .init(operation: .scan, serviceUUIDs: []), nativeContext: native, context: context())
            Issue.record("An unfiltered scan was admitted.")
        } catch HanlinAppleBluetoothError.invalidRequest { }
        #expect(!called)
    }

    @Test func originalContextRevocationPrecedesAuthorizationAndManagerCreation() async throws {
        try requireOriginalDescriptor(.requestAuthorization)
        var checks = 0
        let native = HanlinAppleBluetoothContext(requireCurrent: {
            checks += 1
            throw NSError(domain: "Bluetooth-Host-context-fixture", code: 17)
        })
        do {
            _ = try await HanlinSystemServicesBroker().executeBluetooth(
                .init(operation: .requestAuthorization), nativeContext: native, context: context())
            Issue.record("Revoked original context entered native authorization.")
        } catch {
            let observed = error as NSError
            #expect(observed.domain == "Bluetooth-Host-context-fixture" && observed.code == 17)
        }
        #expect(checks == 1)
    }

    private func fixture(operation: HanlinAppleBluetoothOperation = .writeCharacteristic,
                         termination: HanlinAppleBluetoothTermination = .completed,
                         writeState: HanlinAppleBluetoothWriteState = .acknowledged,
                         contextError: HanlinAppleBluetoothNativeError? = nil) -> HanlinAppleBluetoothResult {
        let first = Date(timeIntervalSinceReferenceDate: 10.125), last = Date(timeIntervalSinceReferenceDate: 12.875)
        return .init(operation: operation, termination: termination, startedAt: first, finishedAt: last,
            managerCreated: true, authorization: .allowedAlways, managerState: .poweredOn,
            peripheralID: "00000000-0000-0000-0000-000000000001",
            connectionRequested: true, connectionEstablished: true,
            disconnectRequested: true, disconnectObserved: false,
            scanStarted: true, scanStopped: true,
            notificationEnableRequested: true, notificationEnabled: true,
            notificationDisableRequested: true, notificationDisableObserved: false,
            cleanupDeadlineExpired: true,
            peripherals: [.init(identifier: "00000000-0000-0000-0000-000000000001",
                name: "Synthetic receipt fixture", advertisedLocalName: "Fixture",
                advertisedServiceUUIDs: ["180F"], rssiDBm: -53, isConnectableAdvertisement: true)],
            services: [.init(uuid: "180F", isPrimary: true,
                characteristics: [.init(uuid: "2A19", nativePropertiesRawValue: "18",
                    properties: ["read", "notify"], isNotifying: true)])],
            values: [.init(sequence: 0, receivedAt: last, valueBase64: "AP8=", byteCount: 2)],
            writeState: writeState,
            writeCallbackObserved: writeState == .acknowledged || writeState == .failedOutcomeUnknown,
            writeByteCount: 2, nativeMaximumWriteBytes: 512,
            nativeError: .init(domain: "Bluetooth-native-fixture", code: "7"),
            disconnectError: .init(domain: "Bluetooth-cleanup-fixture", code: "9"), contextError: contextError)
    }

    @Test(arguments: HanlinAppleBluetoothWriteState.allCases)
    func lateHostFailureRetainsNativeWriteAndCleanupFacts(_ state: HanlinAppleBluetoothWriteState) {
        let source = fixture(writeState: state)
        let result = HanlinSystemServicesBroker.bluetoothReceipt(source,
            afterContextFailure: NSError(domain: "Bluetooth-Host-fixture", code: 31))
        #expect(result.operation == source.operation && result.termination == source.termination)
        #expect(result.startedAt == source.startedAt && result.finishedAt == source.finishedAt)
        #expect(result.managerCreated == source.managerCreated && result.authorization == source.authorization)
        #expect(result.managerState == source.managerState)
        #expect(result.connectionRequested == source.connectionRequested)
        #expect(result.connectionEstablished == source.connectionEstablished)
        #expect(result.disconnectRequested == source.disconnectRequested)
        #expect(result.disconnectObserved == source.disconnectObserved)
        #expect(result.scanStarted == source.scanStarted && result.scanStopped == source.scanStopped)
        #expect(result.notificationEnableRequested == source.notificationEnableRequested)
        #expect(result.notificationEnabled == source.notificationEnabled)
        #expect(result.notificationDisableRequested == source.notificationDisableRequested)
        #expect(result.notificationDisableObserved == source.notificationDisableObserved)
        #expect(result.cleanupDeadlineExpired == source.cleanupDeadlineExpired)
        #expect(result.writeState == state && result.writeCallbackObserved == source.writeCallbackObserved)
        #expect(result.writeByteCount == source.writeByteCount)
        #expect(result.nativeMaximumWriteBytes == source.nativeMaximumWriteBytes)
        #expect(result.nativeError == source.nativeError && result.disconnectError == source.disconnectError)
        #expect(!result.automaticRetryAllowed)
        #expect(result.contextError == .init(domain: "Bluetooth-Host-fixture", code: "31"))
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.scan, .discover, .readCharacteristic, .observeCharacteristic])
    func lateRevocationRedactsIdentityAndEveryReadPayload(_ operation: HanlinAppleBluetoothOperation) {
        let source = fixture(operation: operation, writeState: .notSubmitted)
        let result = HanlinSystemServicesBroker.bluetoothReceipt(source, afterContextFailure: CancellationError())
        #expect(result.peripheralID == nil && result.peripherals.isEmpty)
        #expect(result.services.isEmpty && result.values.isEmpty)
        #expect(result.operation == operation && result.termination == source.termination)
        #expect(result.contextError != nil && !result.automaticRetryAllowed)
    }

    @Test(arguments: HanlinAppleBluetoothTermination.allCases)
    func lateHostFailureCannotReplaceTheFirstNativeCause(_ cause: HanlinAppleBluetoothTermination) {
        let source = fixture(termination: cause)
        let result = HanlinSystemServicesBroker.bluetoothReceipt(source, afterContextFailure: CancellationError())
        #expect(result.termination == cause && result.writeState == .acknowledged)
        #expect(result.writeCallbackObserved && !result.automaticRetryAllowed)
    }

    @Test func repeatedRevocationPreservesTheFirstContextFailureAndReceipt() {
        let first = HanlinSystemServicesBroker.bluetoothReceipt(fixture(),
            afterContextFailure: NSError(domain: "Bluetooth-first-context-fixture", code: 1))
        let second = HanlinSystemServicesBroker.bluetoothReceipt(first,
            afterContextFailure: NSError(domain: "Bluetooth-later-context-fixture", code: 2))
        #expect(first == second)
    }

    @Test(arguments: [Int.min, 0, Int.max])
    func nativeContextErrorKeepsFullIntegerCodeWithoutDescription(_ code: Int) {
        let error = NSError(domain: "Bluetooth-context-fixture", code: code,
            userInfo: [NSLocalizedDescriptionKey: "Fixture private description"])
        let result = HanlinSystemServicesBroker.bluetoothReceipt(fixture(), afterContextFailure: error)
        #expect(result.contextError == .init(domain: "Bluetooth-context-fixture", code: String(code)))
    }
}
#endif
