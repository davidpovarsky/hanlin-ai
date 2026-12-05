#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Uses the original NativeAppSession/controller/DTOs. Injected closures are
/// deterministic lifecycle observations, not replacement Bluetooth managers.
/// No test constructs a CBCentralManager, prompts, scans or writes an accessory.
@MainActor
@Suite("Bluetooth original NativeApp continuation")
struct HanlinAppleBluetoothNativeAppTests {
    private static let peripheralID = "6D279616-86D2-4CD9-B44A-E86D9B6171B3"

    private static func capabilities(
        authorization: HanlinAppleBluetoothAuthorization = .allowedAlways,
        framework: Bool = true, usage: Bool = true
    ) -> HanlinAppleBluetoothCapabilities {
        .init(frameworkAvailable: framework, authorization: authorization,
              nativeAuthorizationRawValue: nil, usageDescriptionPresent: usage)
    }

    private static func request(_ operation: HanlinAppleBluetoothOperation) -> HanlinAppleBluetoothRequest {
        switch operation {
        case .capabilities, .requestAuthorization:
            return .init(operation: operation)
        case .scan:
            return .init(operation: operation, timeoutSeconds: 0.125, serviceUUIDs: ["180F"], maximumResults: 2)
        case .discover:
            return .init(operation: operation, peripheralID: peripheralID, serviceUUIDs: ["180F"])
        case .readCharacteristic:
            return .init(operation: operation, peripheralID: peripheralID,
                         serviceUUID: "180F", characteristicUUID: "2A19")
        case .writeCharacteristic:
            return .init(operation: operation, peripheralID: peripheralID,
                         serviceUUID: "180F", characteristicUUID: "2A19", valueBase64: "AAH/")
        case .observeCharacteristic:
            return .init(operation: operation, timeoutSeconds: 0.5, peripheralID: peripheralID,
                         serviceUUID: "180F", characteristicUUID: "2A19", maximumValues: 2)
        }
    }

    private static func receipt(
        operation: HanlinAppleBluetoothOperation,
        termination: HanlinAppleBluetoothTermination = .completed,
        writeState: HanlinAppleBluetoothWriteState = .acknowledged
    ) -> HanlinAppleBluetoothResult {
        let connected = ![HanlinAppleBluetoothOperation.capabilities, .requestAuthorization, .scan].contains(operation)
        let writing = operation == .writeCharacteristic
        let values: [HanlinAppleBluetoothValue] = [.readCharacteristic, .observeCharacteristic].contains(operation)
            ? [.init(sequence: 1, receivedAt: Date(timeIntervalSinceReferenceDate: 10.125),
                     valueBase64: "AP8=", byteCount: 2)] : []
        return .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSinceReferenceDate: 10.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 11.625),
            managerCreated: true, authorization: .allowedAlways,
            managerState: .poweredOn, peripheralID: connected ? peripheralID : nil,
            connectionRequested: connected, connectionEstablished: connected,
            disconnectRequested: connected, disconnectObserved: connected,
            scanStarted: operation == .scan, scanStopped: operation == .scan,
            notificationEnableRequested: operation == .observeCharacteristic,
            notificationEnabled: operation == .observeCharacteristic,
            notificationDisableRequested: operation == .observeCharacteristic,
            notificationDisableObserved: operation == .observeCharacteristic,
            peripherals: operation == .scan ? [.init(identifier: peripheralID, name: "UI fixture",
                advertisedLocalName: nil, advertisedServiceUUIDs: ["180F"],
                rssiDBm: 0, isConnectableAdvertisement: false)] : [],
            services: operation == .discover ? [.init(uuid: "180F", isPrimary: true,
                characteristics: [.init(uuid: "2A19", nativePropertiesRawValue: "26",
                    properties: ["read", "write_with_response", "notify"], isNotifying: false)])] : [],
            values: values, writeState: writing ? writeState : .notSubmitted,
            writeCallbackObserved: writing && writeState == .acknowledged,
            writeByteCount: writing ? 3 : nil, nativeMaximumWriteBytes: writing ? 20 : nil,
            nativeError: termination == .nativeFailure
                ? .init(domain: "Bluetooth-UI-fixture", code: "9223372036854775807") : nil)
    }

    private func make(
        route: NativeAppRoute? = nil,
        capabilities: @escaping HanlinAppleBluetoothNativeAppController.CapabilitiesProvider = { Self.capabilities() },
        operation: @escaping HanlinAppleBluetoothNativeAppController.Operation
    ) throws -> (NativeAppSession, HanlinAppleBluetoothNativeAppController) {
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleBluetoothNativeAppController(
            context: .init(session: session), capabilities: capabilities, operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.requestAuthorization, .scan, .discover,
                      .readCharacteristic, .writeCharacteristic, .observeCharacteristic])
    func routePreservesExactOriginalRequestWithoutAuthority(_ operation: HanlinAppleBluetoothOperation) throws {
        let request = Self.request(operation)
        let route = try HanlinAppleBluetoothRoute.route(request: request)
        #expect(route.appID == "hanlin.apple.bluetooth" && route.screen == "accessories")
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        #expect(try HanlinAppleBluetoothRoute.request(from: route) == request)
    }

    @Test(arguments: ["context", "canPresentUI", "userGesturePresent", "appSessionID", "budget"])
    func routeCannotSupplySerializedAuthority(_ key: String) throws {
        let json = try Self.request(.scan).encodedJSON()
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: HanlinAppleBluetoothRoute.screen,
                                   payload: .dictionary(["requestJSON": json, key: "untrusted"]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.request(from: route)
        }
    }

    @Test(arguments: [false, true])
    func anotherRouteIdentityIsRejected(_ wrongApp: Bool) throws {
        let route = NativeAppRoute(appID: wrongApp ? "another.app" : HanlinAppleBluetoothRoute.appID,
            screen: wrongApp ? HanlinAppleBluetoothRoute.screen : "another",
            payload: .dictionary(["requestJSON": try Self.request(.scan).encodedJSON()]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.request(from: route)
        }
    }

    @Test func passiveDiscoveryCannotBecomeAnInteractiveRoute() throws {
        #expect(try HanlinAppleBluetoothRoute.request(from: nil) == nil)
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.route(request: .init(operation: .capabilities))
        }
    }

    @Test(arguments: [
        #"{"operation":"scan","serviceUUIDs":["180F"],"canPresentUI":true}"#,
        #"{"operation":"scan","serviceUUIDs":[]}"#,
        #"{"operation":"request_authorization","timeoutSeconds":null}"#,
        #"{"operation":"read_characteristic","peripheralID":"partial name"}"#,
        #"{"operation":"write_characteristic","valueBase64":"%%%"}"#,
        #"{"operation":"observe_characteristic","maximumValues":0}"#
    ])
    func routeUsesTheOriginalStrictNativeDecoder(_ json: String) {
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: HanlinAppleBluetoothRoute.screen,
                                   payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.request(from: route)
        }
    }

    @Test func routeRejectsOversizedUTF8BeforeAnyNativeAction() {
        let json = String(repeating: "א", count: HanlinAppleBluetoothBudget.standard.maximumWireBytes)
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: HanlinAppleBluetoothRoute.screen,
                                   payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.request(from: route)
        }
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.requestAuthorization, .scan, .discover,
                      .readCharacteristic, .writeCharacteristic, .observeCharacteristic])
    func editorRoundTripKeepsNativeIdentifiersBytesAndOptionalDefaults(_ operation: HanlinAppleBluetoothOperation) throws {
        let original = Self.request(operation)
        #expect(try HanlinAppleBluetoothRequestDraft(request: original).request() == original)
    }

    @Test func aNewEditorDoesNotInventAnAccessoryOrServiceFilter() {
        let draft = HanlinAppleBluetoothRequestDraft()
        #expect(draft.peripheralID.isEmpty && draft.serviceUUIDs.isEmpty)
        #expect(throws: HanlinAppleBluetoothError.self) { try draft.request() }
    }

    @Test(arguments: ["", " ", "\t\n", ",", " , \n , "])
    func discoveryRequiresExplicitServiceFiltersBeforeNativeEntry(_ filters: String) async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1
            return Self.receipt(operation: request.operation)
        })
        controller.open()
        controller.draft = .init(request: Self.request(.discover))
        controller.draft.serviceUUIDs = filters
        #expect(controller.draft.peripheralID == Self.peripheralID)
        #expect(throws: HanlinAppleBluetoothError.self) { try controller.draft.request() }
        controller.beginDraft()
        await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.isWorking && controller.lastReceipt == nil)
        #expect(controller.errorMessage != nil)
    }

    @Test(arguments: ["filter", "filterCount", "timeout", "count", "identity", "bytes", "wire", "passive"])
    func malformedEditorDataNeverBecomesAnExecutableRequest(_ defect: String) {
        var draft = HanlinAppleBluetoothRequestDraft(request: Self.request(.scan))
        switch defect {
        case "filter": draft.serviceUUIDs = "a partial service name"
        case "filterCount": draft.serviceUUIDs = Array(repeating: "180F", count: 17).joined(separator: ",")
        case "timeout": draft.timeoutSeconds = "nan"
        case "count": draft.maximumResults = "2.5"
        case "identity":
            draft = .init(request: Self.request(.readCharacteristic)); draft.peripheralID = "another accessory"
        case "bytes":
            draft = .init(request: Self.request(.writeCharacteristic)); draft.valueBase64 = "%%%"
        case "wire":
            draft.serviceUUIDs = String(repeating: "א", count: HanlinAppleBluetoothBudget.standard.maximumWireBytes)
        default: draft.operation = .capabilities
        }
        #expect(throws: (any Error).self) { try draft.request() }
    }

    @Test(arguments: ["missing", "closed", "wrongApp"])
    func originalSessionIdentityIsRequired(_ defect: String) {
        let session = NativeAppSession(appID: defect == "wrongApp" ? "another.app" : HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen)
        if defect == "closed" { session.close() }
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidSession) {
            try HanlinAppleBluetoothNativeAppController(context: .init(session: defect == "missing" ? nil : session))
        }
    }

    @Test func anotherOriginalPlatformSessionCannotBeBorrowed() {
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID, presentationStyle: .fullScreen)
        let platform = NativeAppPlatformServices.default(appID: HanlinAppleBluetoothRoute.appID,
            modelContext: nil, openURL: nil, capabilityRegistry: .shared, sessionID: UUID())
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidSession) {
            try HanlinAppleBluetoothNativeAppController(context: .init(session: session, platform: platform))
        }
    }

    @Test func openingRefreshingAndForegroundNeverStartANativeOperation() async throws {
        var calls = 0; var observations = 0
        let (_, controller) = try make(capabilities: {
            observations += 1; return Self.capabilities()
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.refreshAvailability()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(observations == 2 && calls == 0 && controller.lastReceipt == nil)
    }

    @Test(arguments: ["framework", "usage", "denied", "restricted", "unknown", "unavailable"])
    func unavailablePassiveFactsDoNotStartTheNativeManager(_ defect: String) async throws {
        let authorization: HanlinAppleBluetoothAuthorization = switch defect {
        case "denied": .denied
        case "restricted": .restricted
        case "unknown": .unknown
        case "unavailable": .unavailable
        default: .allowedAlways
        }
        var calls = 0
        let (_, controller) = try make(capabilities: {
            Self.capabilities(authorization: authorization, framework: defect != "framework", usage: defect != "usage")
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.begin(request: Self.request(.scan))
        await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.canRun(.scan))
    }

    @Test func onlyExplicitAuthorizationCanRunFromNotDetermined() async throws {
        var authorization = HanlinAppleBluetoothAuthorization.notDetermined
        var calls: [HanlinAppleBluetoothOperation] = []
        let (_, controller) = try make(capabilities: { Self.capabilities(authorization: authorization) },
            operation: { request, nativeContext in
                try nativeContext.requireCurrent(); calls.append(request.operation)
                authorization = .allowedAlways
                return Self.receipt(operation: request.operation)
            })
        controller.open(); controller.begin(request: Self.request(.scan))
        await controller.waitForCurrentOperation()
        #expect(calls.isEmpty && controller.canRun(.requestAuthorization))
        controller.requestAuthorization(); await controller.waitForCurrentOperation()
        #expect(calls == [.requestAuthorization] && controller.capabilities?.authorization == .allowedAlways)
    }

    @Test(arguments: ["hidden", "background", "inactive"])
    func aNewActionRequiresTheOriginalActiveVisibleScene(_ state: String) async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open()
        controller.presentationChanged(visible: state != "hidden", foreground: state != "background",
                                       active: state != "inactive")
        controller.begin(request: Self.request(.scan)); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.canRun(.scan))
    }

    @Test func oneExplicitActionIsAdmittedAndJoined() async throws {
        let gate = BluetoothNativeAppSuspension(); var calls = 0
        let (_, controller) = try make(operation: { request, nativeContext in
            calls += 1; try nativeContext.requireCurrent()
            await gate.value(); try nativeContext.requireCurrent()
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        await gate.waitUntilStarted()
        controller.begin(request: Self.request(.discover))
        #expect(calls == 1 && controller.isWorking)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && !controller.isWorking && controller.lastReceipt?.termination == .completed)
    }

    @Test func mutableCallerContextCannotChangeTheSealedInitialWrite() async throws {
        let original = Self.request(.writeCharacteristic)
        let route = try HanlinAppleBluetoothRoute.route(request: original)
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        var context = NativeAppContext(session: session)
        var observed: HanlinAppleBluetoothRequest?
        let controller = try HanlinAppleBluetoothNativeAppController(context: context,
            capabilities: { Self.capabilities() }, operation: { request, _ in
                observed = request; return Self.receipt(operation: request.operation)
            })
        context.initialRoute = try HanlinAppleBluetoothRoute.route(request: Self.request(.scan))
        controller.draft = .init(request: Self.request(.readCharacteristic))
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); controller.beginInitialRequest(); await controller.waitForCurrentOperation()
        #expect(observed == original && controller.initialRequest == original)
    }

    @Test func editingDraftAfterStartCannotChangeTheSubmittedValue() async throws {
        let gate = BluetoothNativeAppSuspension()
        var observed: HanlinAppleBluetoothRequest?
        let (_, controller) = try make(operation: { request, _ in
            await gate.value(); observed = request
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.draft = .init(request: Self.request(.writeCharacteristic))
        controller.beginDraft(); await gate.waitUntilStarted()
        controller.draft.valueBase64 = "AQ=="
        controller.draft.peripheralID = UUID().uuidString
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(observed == Self.request(.writeCharacteristic))
        #expect(controller.lastReceipt?.writeState == .acknowledged)
    }

    @Test func foregroundInactiveAuthorizationSheetKeepsTheExistingCall() async throws {
        let gate = BluetoothNativeAppSuspension(); var remainedCurrent = false
        let (_, controller) = try make(capabilities: { Self.capabilities(authorization: .notDetermined) },
            operation: { request, nativeContext in
                try nativeContext.requireCurrent(); await gate.value()
                try nativeContext.requireCurrent(); remainedCurrent = !Task.isCancelled
                return Self.receipt(operation: request.operation)
            })
        controller.open(); controller.requestAuthorization(); await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(remainedCurrent && controller.lastReceipt?.termination == .completed)
        #expect(controller.lastReceipt?.contextError == nil && !controller.canInteract)
    }

    @Test func backgroundCancelsAndReturningForegroundDoesNotReplay() async throws {
        let gate = BluetoothNativeAppSuspension(); var calls = 0; var cancelled = false
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; await gate.value(); cancelled = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        controller.open(); controller.begin(request: Self.request(.readCharacteristic))
        await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancelled && controller.lastReceipt?.values.isEmpty == true)
        #expect(controller.lastReceipt?.peripheralID == nil && controller.lastReceipt?.contextError != nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && controller.lastReceipt?.values.isEmpty == true)
    }

    @Test(arguments: [HanlinAppleBluetoothWriteState.submittedOutcomeUnknown, .acknowledged, .failedOutcomeUnknown])
    func originalSessionClosureRetainsTheActualLateWriteObservation(_ state: HanlinAppleBluetoothWriteState) async throws {
        let gate = BluetoothNativeAppSuspension(); var cancelled = false
        let expected = Self.receipt(operation: .writeCharacteristic, termination: .cancelled, writeState: state)
        let (session, controller) = try make(operation: { _, _ in
            await gate.value(); cancelled = Task.isCancelled
            return expected
        })
        controller.open(); controller.begin(request: Self.request(.writeCharacteristic))
        await gate.waitUntilStarted()
        session.close(); gate.finish(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.lastReceipt)
        #expect(cancelled && !controller.canInteract)
        #expect(receipt.termination == expected.termination && receipt.writeState == state)
        #expect(receipt.writeCallbackObserved == expected.writeCallbackObserved)
        #expect(receipt.writeByteCount == 3 && receipt.nativeMaximumWriteBytes == 20)
        #expect(receipt.peripheralID == nil && receipt.contextError != nil && !receipt.automaticRetryAllowed)
    }

    @Test(arguments: [HanlinAppleBluetoothTermination.completed, .cancelled, .timedOut, .nativeFailure])
    func cancellationPreservesFirstCauseAndNativeEffectReceipt(_ cause: HanlinAppleBluetoothTermination) async throws {
        let gate = BluetoothNativeAppSuspension()
        let expected = Self.receipt(operation: .writeCharacteristic, termination: cause)
        let (_, controller) = try make(operation: { _, _ in await gate.value(); return expected })
        controller.open(); controller.begin(request: Self.request(.writeCharacteristic))
        await gate.waitUntilStarted()
        controller.cancelCurrentOperation(); gate.finish(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.lastReceipt)
        #expect(receipt.termination == expected.termination && receipt.writeState == expected.writeState)
        #expect(receipt.nativeError == expected.nativeError && receipt.disconnectError == expected.disconnectError)
        #expect(receipt.writeCallbackObserved == expected.writeCallbackObserved)
        #expect(receipt.connectionRequested == expected.connectionRequested)
        #expect(receipt.connectionEstablished == expected.connectionEstablished)
        #expect(receipt.disconnectRequested == expected.disconnectRequested && receipt.disconnectObserved == expected.disconnectObserved)
        #expect(receipt.startedAt == expected.startedAt && receipt.finishedAt == expected.finishedAt)
        #expect(receipt.contextError != nil && receipt.peripheralID == nil && !receipt.automaticRetryAllowed)
    }

    @Test(arguments: ["hidden", "background", "closed"])
    func completedReadIsWithheldWhenTheOriginalContextEnds(_ change: String) async throws {
        let (session, controller) = try make(operation: { request, _ in Self.receipt(operation: request.operation) })
        controller.open(); controller.begin(request: Self.request(.readCharacteristic))
        await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt?.values.count == 1)
        if change == "closed" { session.close() }
        else {
            controller.presentationChanged(visible: change != "hidden", foreground: change != "background", active: false)
        }
        let receipt = try #require(controller.lastReceipt)
        #expect(receipt.values.isEmpty && receipt.services.isEmpty && receipt.peripherals.isEmpty)
        #expect(receipt.peripheralID == nil && receipt.contextError != nil && receipt.termination == .completed)
    }

    @Test func returnedReadAfterUserCancellationKeepsOnlyTheRedactedReceipt() async throws {
        let gate = BluetoothNativeAppSuspension()
        let (_, controller) = try make(operation: { request, _ in
            await gate.value(); return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.observeCharacteristic))
        await gate.waitUntilStarted()
        controller.cancelCurrentOperation(); gate.finish(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.lastReceipt)
        #expect(receipt.values.isEmpty && receipt.peripheralID == nil && receipt.contextError != nil)
        #expect(receipt.termination == .completed && receipt.notificationDisableObserved)
    }

    @Test func selectingExactReturnedIdentifiersChangesOnlyEditorData() async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.scan))
        await controller.waitForCurrentOperation()
        controller.selectPeripheral("a partial name")
        #expect(controller.draft.peripheralID.isEmpty)
        controller.selectPeripheral(Self.peripheralID)
        #expect(controller.draft.peripheralID == Self.peripheralID && controller.draft.operation == .discover)
        #expect(calls == 1)
        controller.beginDraft(); await controller.waitForCurrentOperation()
        controller.selectCharacteristic(serviceUUID: "another", characteristicUUID: "2A19")
        #expect(controller.draft.characteristicUUID.isEmpty)
        controller.selectCharacteristic(serviceUUID: "180F", characteristicUUID: "2A19")
        #expect(controller.draft.peripheralID == Self.peripheralID && controller.draft.serviceUUID == "180F")
        #expect(controller.draft.characteristicUUID == "2A19" && calls == 2)
    }

    @Test func mismatchedReturnedOperationIsNotShownAsTheRequestedResult() async throws {
        let (_, controller) = try make(operation: { _, _ in Self.receipt(operation: .writeCharacteristic) })
        controller.open(); controller.begin(request: Self.request(.readCharacteristic))
        await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt == nil && controller.errorMessage != nil)
    }

    @Test func invalidEditorInputFailsBeforeTheOperationClosure() async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.beginDraft(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.isWorking && controller.errorMessage != nil)
    }

    @Test func registrationUsesTheOriginalWriteCapabilityAndNoAutomaticAssistantTools() {
        let registration = HanlinAppleBluetoothRegistration().descriptor
        #expect(registration.capabilities.count == 1)
        #expect(registration.capabilities.first?.id.rawValue == "bluetooth")
        #expect(registration.capabilities.first?.risk == .write)
        #expect(registration.capabilities.first?.requiresSystemAuthorization == true)
        #expect(HanlinAppleBluetoothNativeAppModule().manifest.areAssistantToolsEnabledByDefault == false)
    }
}

@MainActor
private final class BluetoothNativeAppSuspension {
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
    func finish() { continuation?.resume(); continuation = nil }
}
#endif
