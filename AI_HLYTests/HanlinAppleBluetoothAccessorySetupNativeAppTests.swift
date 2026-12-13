#if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original NativeAppSession, route, controller and native DTOs. The injected
/// closures observe UI lifetime only; they never construct an ASAccessorySession,
/// native product profile, radio manager, picker or physical accessory.
@MainActor
@Suite("Accessory setup in the original Bluetooth NativeApp")
struct HanlinAppleBluetoothAccessorySetupNativeAppTests {
    private static let accessoryID = "6D279616-86D2-4CD9-B44A-E86D9B6171B3"
    private static let anotherID = "27B42FD1-2B3E-4ABA-AEEA-334EE05B2A6B"
    nonisolated private static let operations: [HanlinAppleAccessorySetupOperation] =
        [.accessories, .showPicker, .renameAccessory, .removeAccessory]

    private static func capabilities(
        supported: Bool = true, provided: Bool = true, valid: Bool = true,
        operations: [HanlinAppleAccessorySetupOperation] = Self.operations,
        profileIDs: [String] = ["profile-a", "profile-b"]
    ) -> HanlinAppleAccessorySetupCapabilities {
        .init(platformSupported: supported, configurationProvided: provided,
              configuredProfileCount: profileIDs.count, configurationValid: valid,
              configurationIssues: valid ? [] : ["fixture_invalid_configuration"],
              configuredOperations: operations,
              configuredProfiles: profileIDs.map { .init(id: $0, displayName: "Fixture " + $0) })
    }

    private static func request(
        _ operation: HanlinAppleAccessorySetupOperation
    ) -> HanlinAppleAccessorySetupRequest {
        switch operation {
        case .capabilities: .init(operation: operation)
        case .accessories: .init(operation: operation, timeoutSeconds: 0.125)
        case .showPicker: .init(operation: operation, profileIDs: ["profile-b", "profile-a"], timeoutSeconds: 0.125)
        case .renameAccessory, .removeAccessory:
            .init(operation: operation, accessoryID: accessoryID, timeoutSeconds: 0.125)
        }
    }

    private static func receipt(
        operation: HanlinAppleAccessorySetupOperation,
        termination: HanlinAppleAccessorySetupTermination = .completed,
        submitted: Bool = true, observed: Bool = true,
        completionError: HanlinAppleBluetoothNativeError? = nil,
        contextError: HanlinAppleBluetoothNativeError? = nil
    ) -> HanlinAppleAccessorySetupResult {
        let accessory = HanlinAppleAccessorySetupAccessory(
            bluetoothIdentifier: accessoryID, displayName: "UI DTO fixture",
            authorization: .authorized, nativeStateRawValue: "2")
        return .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSinceReferenceDate: 10.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 11.625),
            sessionCreated: true, activationObserved: true,
            actionSubmitted: submitted, completionObserved: observed,
            pickerPresented: operation == .showPicker, pickerDismissed: operation == .showPicker,
            invalidationRequested: true, invalidationObserved: false,
            cleanupDeadlineExpired: true, responseLimitExceeded: true,
            accessoryAddedObserved: operation == .showPicker,
            accessoryChangedObserved: operation == .renameAccessory,
            accessoryRemovedObserved: operation == .removeAccessory,
            targetAccessoryID: [.renameAccessory, .removeAccessory].contains(operation) ? accessoryID : nil,
            accessories: [accessory],
            events: [.init(kind: .accessoryChanged, nativeTypeRawValue: "9223372036854775807",
                           receivedAt: Date(timeIntervalSinceReferenceDate: 10.875), accessory: accessory)],
            nativeError: .init(domain: "Accessory-UI-native-fixture", code: "-12"),
            completionError: completionError, contextError: contextError)
    }

    private func make(
        route: NativeAppRoute? = nil,
        capabilities: @escaping HanlinAppleBluetoothAccessorySetupController.CapabilitiesProvider = { Self.capabilities() },
        operation: @escaping HanlinAppleBluetoothAccessorySetupController.Operation
    ) throws -> (NativeAppSession, HanlinAppleBluetoothAccessorySetupController) {
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID, presentationStyle: .fullScreen,
            initialRoute: route ?? HanlinAppleBluetoothRoute.accessorySetupOverviewRoute)
        let controller = try HanlinAppleBluetoothAccessorySetupController(
            context: .init(session: session), capabilities: capabilities, operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    @Test func overviewIsAnEmptySubrouteOfTheExistingApp() throws {
        let route = HanlinAppleBluetoothRoute.accessorySetupOverviewRoute
        let decoded = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        let encoded = try HanlinAppleBluetoothRoute.accessorySetupRoute()
        #expect(route.appID == HanlinAppleBluetoothRoute.appID && route.screen == "accessory_setup")
        #expect(route.payload.values.isEmpty && decoded == nil && encoded == route)
        #expect(HanlinAppleBluetoothRoute.isAccessorySetupRoute(route))
        #expect(!HanlinAppleBluetoothRoute.isAccessorySetupRoute(nil))
    }

    @Test(arguments: Self.operations)
    func routePreservesOnlyTheImmutableNativeRequest(_ operation: HanlinAppleAccessorySetupOperation) throws {
        let request = Self.request(operation)
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: request)
        let decoded = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        #expect(route.appID == "hanlin.apple.bluetooth" && route.screen == "accessory_setup")
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        #expect(decoded == request)
    }

    @Test(arguments: ["context", "canPresentUI", "userGesturePresent", "appSessionID",
                      "budget", "configuration", "image", "discoveryDescriptor"])
    func routeCannotSupplyAuthorityOrNativeProductConfiguration(_ key: String) throws {
        let json = try Self.request(.showPicker).encodedJSON()
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: "accessory_setup",
            payload: .dictionary(["requestJSON": json, key: "untrusted"]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        }
    }

    @Test(arguments: [false, true])
    func aDifferentAppOrScreenDoesNotEnterTheAccessorySubroute(_ wrongApp: Bool) throws {
        let json = try Self.request(.accessories).encodedJSON()
        let route = NativeAppRoute(appID: wrongApp ? "another.app" : HanlinAppleBluetoothRoute.appID,
            screen: wrongApp ? "accessory_setup" : HanlinAppleBluetoothRoute.screen,
            payload: .dictionary(["requestJSON": json]))
        #expect(!HanlinAppleBluetoothRoute.isAccessorySetupRoute(route))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        }
    }

    @Test func capabilitiesCannotBecomeAnInteractiveActionRoute() {
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRoute(request: .init(operation: .capabilities))
        }
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: "accessory_setup",
            payload: .dictionary(["requestJSON": #"{"operation":"capabilities"}"#]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        }
    }

    @Test(arguments: [
        #"{"operation":"accessories","canPresentUI":true}"#,
        #"{"operation":"accessories","timeoutSeconds":null}"#,
        #"{"operation":"show_picker","profileIDs":[]}"#,
        #"{"operation":"show_picker","profileIDs":["same","same"]}"#,
        #"{"operation":"show_picker","profileIDs":["not a logical ID"]}"#,
        #"{"operation":"rename_accessory","accessoryID":"partial name"}"#,
        #"{"operation":"remove_accessory","newName":"renamed"}"#,
        #"{"operation":"accessories","timeoutSeconds":0}"#
    ])
    func routeRetainsTheOriginalStrictNativeAdmission(_ json: String) {
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: "accessory_setup",
            payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        }
    }

    @Test func originalUTF8WireBoundRejectsAnOversizedRoute() {
        let json = String(repeating: "א", count: HanlinAppleAccessorySetupBudget.standard.maximumWireBytes)
        let route = NativeAppRoute(appID: HanlinAppleBluetoothRoute.appID, screen: "accessory_setup",
            payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        }
    }

    @Test(arguments: ["missing", "closed", "wrongApp"])
    func theOriginalLiveSessionIsRequired(_ defect: String) {
        let route = HanlinAppleBluetoothRoute.accessorySetupOverviewRoute
        let session = NativeAppSession(appID: defect == "wrongApp" ? "another.app" : HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        if defect == "closed" { session.close() }
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidSession) {
            try HanlinAppleBluetoothAccessorySetupController(
                context: .init(session: defect == "missing" ? nil : session, initialRoute: route))
        }
    }

    @Test func aMissingSubrouteDoesNotBecomeAnImplicitAction() {
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID, presentationStyle: .fullScreen)
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidRoute) {
            try HanlinAppleBluetoothAccessorySetupController(context: .init(session: session))
        }
    }

    @Test(arguments: [false, true])
    func aDifferentOriginalPlatformIdentityCannotBeBorrowed(_ wrongApp: Bool) {
        let route = HanlinAppleBluetoothRoute.accessorySetupOverviewRoute
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        let platform = NativeAppPlatformServices.default(
            appID: wrongApp ? "another.app" : HanlinAppleBluetoothRoute.appID,
            modelContext: nil, openURL: nil, capabilityRegistry: .shared,
            sessionID: wrongApp ? session.id : UUID())
        #expect(throws: HanlinAppleBluetoothRoute.Failure.invalidSession) {
            try HanlinAppleBluetoothAccessorySetupController(context: .init(session: session, platform: platform))
        }
    }

    @Test func openingRefreshingAndForegroundChangesRemainPassive() async throws {
        var observations = 0; var calls = 0
        let (_, controller) = try make(capabilities: {
            observations += 1; return Self.capabilities()
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.refreshAvailability()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        await controller.waitForCurrentOperation()
        #expect(observations == 2 && calls == 0 && controller.lastReceipt == nil)
        #expect(controller.initialRequest == nil && !controller.canShowPicker)
        #expect(controller.capabilities?.nativeSessionCreated == false)
        #expect(controller.capabilities?.hardwareSupportObserved == false)
    }

    @Test(arguments: ["direct", "inactive", "closed", "hidden"])
    func actualPresentationRestorationRefreshesOnlyPassiveFactsWithoutOpen(_ transition: String) async throws {
        let initial = Self.request(.showPicker)
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: initial)
        var observations = 0; var calls = 0
        let (session, controller) = try make(route: route, capabilities: {
            observations += 1; return Self.capabilities()
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.selectProfile("profile-a", selected: true)
        #expect(observations == 1 && controller.canRunInitialRequest)
        controller.presentationChanged(visible: true, foreground: false, active: false)
        #expect(controller.capabilities == nil && controller.selectedProfileIDs.isEmpty)
        if transition == "inactive" {
            controller.presentationChanged(visible: true, foreground: true, active: false)
            #expect(controller.capabilities == nil && observations == 1)
        }
        if transition == "closed" { session.close() }
        // The real View uses this same lifecycle method. No explicit open() or
        // refreshAvailability() is called to repair the state after background.
        controller.presentationChanged(visible: transition != "hidden", foreground: true, active: true)
        await controller.waitForCurrentOperation()
        let visibleAndCurrent = transition != "closed" && transition != "hidden"
        #expect(observations == (visibleAndCurrent ? 2 : 1) && calls == 0)
        #expect(controller.canRunInitialRequest == visibleAndCurrent)
        #expect(controller.initialRequest == initial && controller.selectedProfileIDs.isEmpty)
        #expect((controller.capabilities != nil) == visibleAndCurrent)
        if visibleAndCurrent {
            controller.readAccessories(); await controller.waitForCurrentOperation()
            #expect(calls == 1)
        } else {
            controller.beginInitialRequest(); await controller.waitForCurrentOperation()
            #expect(calls == 0 && controller.lastReceipt == nil)
        }
    }

    @Test(arguments: ["visible", "hidden", "closed"])
    func restorationDuringCancelledCleanupRefreshesFromTheCurrentViewContext(_ finalState: String) async throws {
        let gate = AccessorySetupUISuspension()
        var observations = 0; var calls = 0; var nativeTaskWasCancelled = false
        let (session, controller) = try make(capabilities: {
            // Mirrors the actual original Host's passive authority check.
            try Task.checkCancellation()
            observations += 1
            return Self.capabilities()
        }, operation: { request, _ in
            calls += 1; await gate.value(); nativeTaskWasCancelled = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        controller.open(); controller.readAccessories(); await gate.waitUntilStarted()
        defer { gate.finish() }
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(controller.isWorking && controller.capabilities == nil && observations == 1 && calls == 1)
        if finalState == "hidden" {
            controller.presentationChanged(visible: false, foreground: true, active: true)
        } else if finalState == "closed" { session.close() }
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(nativeTaskWasCancelled && !controller.isWorking && observations == 1)
        // This is the same synchronous hook used by the View's isWorking
        // observer, after the original invocation has actually joined.
        controller.operationDidJoin()
        #expect(observations == (finalState == "visible" ? 2 : 1) && calls == 1)
        #expect((controller.capabilities != nil) == (finalState == "visible"))
        #expect(controller.lastReceipt?.termination == .cancelled)
        #expect(controller.lastReceipt?.contextError != nil && controller.lastReceipt?.accessories.isEmpty == true)
        #expect(controller.lastReceipt?.responseLimitExceeded == true)
        #expect(controller.lastReceipt?.effectState == .nativeAcknowledged)
    }

    @Test(arguments: ["unsupported", "unconfigured", "invalid", "noOperations"])
    func unavailablePassiveFactsKeepEveryActionUnavailable(_ defect: String) async throws {
        var calls = 0
        let (_, controller) = try make(capabilities: {
            Self.capabilities(supported: defect != "unsupported", provided: defect != "unconfigured",
                valid: defect != "invalid", operations: defect == "noOperations" ? [] : Self.operations)
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open()
        for operation in Self.operations { controller.begin(request: Self.request(operation)) }
        await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.isWorking)
        #expect(Self.operations.allSatisfy { !controller.canRun($0) })
        #expect(!controller.canRun(.capabilities))
    }

    @Test func missingOriginalMembershipDoesNotFabricateConfiguredCapabilities() async throws {
        var calls = 0
        let (_, controller) = try make(capabilities: {
            throw NSError(domain: "Original membership fixture", code: 1)
        }, operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(controller.capabilities == nil && controller.visibleConfiguredProfiles.isEmpty)
        #expect(controller.errorMessage != nil && calls == 0 && controller.lastReceipt == nil)
    }

    @Test(arguments: Self.operations)
    func onlyTheConfiguredOperationCanRun(_ enabled: HanlinAppleAccessorySetupOperation) throws {
        let (_, controller) = try make(capabilities: { Self.capabilities(operations: [enabled]) },
                                      operation: { request, _ in Self.receipt(operation: request.operation) })
        controller.open()
        #expect(controller.canRun(enabled))
        #expect(Self.operations.filter { $0 != enabled }.allSatisfy { !controller.canRun($0) })
        #expect(!controller.canRun(.capabilities))
    }

    @Test func profileSelectionUsesOnlyHostSummariesAndStartsNothing() async throws {
        var calls = 0; var observed: HanlinAppleAccessorySetupRequest?
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; observed = request; return Self.receipt(operation: request.operation)
        })
        controller.open()
        controller.selectProfile("not-configured", selected: true)
        #expect(controller.selectedProfileIDs.isEmpty && !controller.canShowPicker)
        controller.selectProfile("profile-b", selected: true)
        controller.selectProfile("profile-a", selected: true)
        controller.selectProfile("profile-b", selected: false)
        #expect(calls == 0 && controller.canShowPicker && controller.selectedProfileIDs == ["profile-a"])
        controller.showPicker(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && observed?.profileIDs == ["profile-a"])
        #expect(observed?.accessoryID == nil && observed?.timeoutSeconds == nil)
    }

    @Test(arguments: [false, true])
    func unknownProfileIDsFailBeforeInvokingTheHost(_ initial: Bool) async throws {
        let request = HanlinAppleAccessorySetupRequest(operation: .showPicker, profileIDs: ["unknown-profile"])
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: request)
        var calls = 0
        let (_, controller) = try make(route: initial ? route : nil, operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open()
        if initial {
            #expect(!controller.canRunInitialRequest)
            controller.beginInitialRequest()
        } else { controller.begin(request: request) }
        await controller.waitForCurrentOperation()
        #expect(calls == 0 && controller.errorMessage != nil && controller.lastReceipt == nil)
    }

    @Test func callerContextMutationCannotRetargetTheInitialRemoval() async throws {
        let original = Self.request(.removeAccessory)
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: original)
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        var context = NativeAppContext(session: session)
        var observed: HanlinAppleAccessorySetupRequest?
        let controller = try HanlinAppleBluetoothAccessorySetupController(context: context,
            capabilities: { Self.capabilities() }, operation: { request, _ in
                observed = request; return Self.receipt(operation: request.operation)
            })
        context.initialRoute = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: Self.request(.showPicker))
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); controller.beginInitialRequest(); await controller.waitForCurrentOperation()
        #expect(observed == original && controller.initialRequest == original)
    }

    @Test func anExplicitActionInvokesTheHostOnceAndRetainsItsRequest() async throws {
        let gate = AccessorySetupUISuspension(); var calls = 0
        var observed: HanlinAppleAccessorySetupRequest?
        let (_, controller) = try make(operation: { request, nativeContext in
            calls += 1; try nativeContext.requireCurrent()
            await gate.value(); observed = request; try nativeContext.requireCurrent()
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.selectProfile("profile-a", selected: true)
        controller.showPicker(); await gate.waitUntilStarted()
        defer { gate.finish() }
        controller.selectProfile("profile-b", selected: true)
        controller.readAccessories()
        #expect(calls == 1 && controller.isWorking && controller.activeOperation == .showPicker)
        #expect(controller.selectedProfileIDs == ["profile-a"])
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && observed?.operation == .showPicker && observed?.profileIDs == ["profile-a"])
        #expect(!controller.isWorking && controller.activeOperation == nil)
    }

    @Test(arguments: ["hidden", "background", "inactive"])
    func aNewActionRequiresTheOriginalVisibleActiveScene(_ change: String) async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open()
        controller.presentationChanged(visible: change != "hidden", foreground: change != "background",
                                       active: change != "inactive")
        controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.canInteract)
    }

    @Test func cancellationBeforeTheTaskStartsDoesNotInvokeTheHost() async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.readAccessories()
        controller.cancelCurrentOperation(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && controller.lastReceipt == nil && !controller.isWorking)
    }

    @Test func aForegroundInactiveNativeSheetKeepsOnlyTheExistingInvocation() async throws {
        let gate = AccessorySetupUISuspension(); var currentAfterSheet = false
        let (_, controller) = try make(operation: { request, nativeContext in
            try nativeContext.requireCurrent(); await gate.value()
            try nativeContext.requireCurrent(); currentAfterSheet = !Task.isCancelled
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.showPicker)); await gate.waitUntilStarted()
        defer { gate.finish() }
        controller.presentationChanged(visible: true, foreground: true, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(currentAfterSheet && !controller.canInteract && controller.lastReceipt?.contextError == nil)
        #expect(controller.lastReceipt?.pickerPresented == true && controller.lastReceipt?.pickerDismissed == true)
    }

    @Test(arguments: ["hidden", "background", "closed"])
    func endingPresentationCancelsAndForegroundDoesNotReplay(_ change: String) async throws {
        let gate = AccessorySetupUISuspension(); var calls = 0; var cancelled = false
        let (session, controller) = try make(operation: { request, _ in
            calls += 1; await gate.value(); cancelled = Task.isCancelled
            return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: Self.request(.removeAccessory))
        await gate.waitUntilStarted(); defer { gate.finish() }
        if change == "closed" { session.close() }
        else {
            controller.presentationChanged(visible: change != "hidden", foreground: change != "background", active: false)
        }
        gate.finish(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.lastReceipt)
        #expect(cancelled && receipt.contextError != nil && receipt.accessories.isEmpty && receipt.events.isEmpty)
        #expect(receipt.targetAccessoryID == nil && receipt.effectState == .nativeAcknowledged)
        #expect(receipt.responseLimitExceeded && receipt.cleanupDeadlineExpired)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.open(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && controller.lastReceipt?.accessories.isEmpty == true)
    }

    @Test func cancellationWaitsForTheOriginalInvocationToJoin() async throws {
        let gate = AccessorySetupUISuspension(); let waiterEntered = AccessorySetupUISignal()
        var joined = false; var cancelled = false
        let (_, controller) = try make(operation: { request, _ in
            await gate.value(); cancelled = Task.isCancelled
            return Self.receipt(operation: request.operation, termination: .cancelled)
        })
        controller.open(); controller.readAccessories(); await gate.waitUntilStarted()
        defer { gate.finish() }
        let waiter = Task { @MainActor in
            waiterEntered.signal()
            await controller.cancelAndWait()
            joined = true
        }
        await waiterEntered.wait()
        #expect(controller.isWorking && !joined)
        gate.finish(); await waiter.value
        #expect(joined && cancelled && !controller.isWorking && !controller.canDisplayIdentity)
        #expect(controller.lastReceipt?.termination == .cancelled && controller.lastReceipt?.contextError != nil)
    }

    @Test(arguments: HanlinAppleAccessorySetupTermination.allCases)
    func lateCancellationPreservesFirstCauseCleanupAndResponseLimit(
        _ termination: HanlinAppleAccessorySetupTermination
    ) async throws {
        let gate = AccessorySetupUISuspension()
        let expected = Self.receipt(operation: .removeAccessory, termination: termination)
        let (_, controller) = try make(operation: { _, _ in await gate.value(); return expected })
        controller.open(); controller.begin(request: Self.request(.removeAccessory))
        await gate.waitUntilStarted(); defer { gate.finish() }
        controller.cancelCurrentOperation(); gate.finish(); await controller.waitForCurrentOperation()
        let actual = try #require(controller.lastReceipt)
        #expect(actual.termination == termination && actual.effectState == expected.effectState)
        #expect(actual.startedAt == expected.startedAt && actual.finishedAt == expected.finishedAt)
        #expect(actual.sessionCreated == expected.sessionCreated && actual.activationObserved == expected.activationObserved)
        #expect(actual.actionSubmitted == expected.actionSubmitted && actual.completionObserved == expected.completionObserved)
        #expect(actual.completionSucceeded == expected.completionSucceeded && actual.nativeError == expected.nativeError)
        #expect(actual.invalidationRequested == expected.invalidationRequested && actual.invalidationObserved == expected.invalidationObserved)
        #expect(actual.cleanupDeadlineExpired && actual.responseLimitExceeded && actual.accessoryRemovedObserved)
        #expect(actual.targetAccessoryID == nil && actual.accessories.isEmpty && actual.events.isEmpty)
        #expect(actual.contextError != nil && !actual.automaticRetryAllowed)
    }

    @Test(arguments: HanlinAppleAccessorySetupEffectState.allCases)
    func lateSessionClosureDoesNotRewriteNativeAcknowledgment(
        _ effect: HanlinAppleAccessorySetupEffectState
    ) async throws {
        let completionError: HanlinAppleBluetoothNativeError? = effect == .failedOutcomeUnknown
            ? .init(domain: "Completion fixture", code: "9007199254740993") : nil
        let previousContextError = HanlinAppleBluetoothNativeError(domain: "First context fixture", code: "-71")
        let expected = Self.receipt(operation: .removeAccessory, termination: .timedOut,
            submitted: effect != .notSubmitted,
            observed: [.nativeAcknowledged, .failedOutcomeUnknown].contains(effect),
            completionError: completionError, contextError: previousContextError)
        let gate = AccessorySetupUISuspension()
        let (session, controller) = try make(operation: { _, _ in await gate.value(); return expected })
        controller.open(); controller.begin(request: Self.request(.removeAccessory))
        await gate.waitUntilStarted(); defer { gate.finish() }
        session.close(); gate.finish(); await controller.waitForCurrentOperation()
        let actual = try #require(controller.lastReceipt)
        #expect(actual.termination == .timedOut && actual.effectState == effect)
        #expect(actual.completionSucceeded == expected.completionSucceeded)
        #expect(actual.completionError == completionError && actual.contextError == previousContextError)
        #expect(actual.responseLimitExceeded && actual.cleanupDeadlineExpired)
        #expect(actual.targetAccessoryID == nil && actual.accessories.isEmpty && actual.events.isEmpty)
    }

    @Test(arguments: ["hidden", "background", "closed"])
    func completedIdentityDataIsWithheldImmediatelyWhenContextEnds(_ change: String) async throws {
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: Self.request(.removeAccessory))
        let (session, controller) = try make(route: route, operation: { request, _ in
            Self.receipt(operation: request.operation)
        })
        controller.open(); controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt?.accessories.count == 1 && controller.visibleConfiguredProfiles.count == 2)
        #expect(controller.visibleInitialRequest != nil)
        if change == "closed" { session.close() }
        else {
            controller.presentationChanged(visible: change != "hidden", foreground: change != "background", active: false)
        }
        let actual = try #require(controller.lastReceipt)
        #expect(actual.contextError != nil && actual.accessories.isEmpty && actual.events.isEmpty)
        #expect(actual.termination == .completed && actual.responseLimitExceeded && actual.cleanupDeadlineExpired)
        #expect(controller.visibleInitialRequest == nil && controller.visibleConfiguredProfiles.isEmpty)
        #expect(!controller.canDisplayIdentity && !controller.canInteract)
    }

    @Test func aDifferentReturnedOperationCannotBePresentedAsTheRequestedResult() async throws {
        let (_, controller) = try make(operation: { _, _ in Self.receipt(operation: .removeAccessory) })
        controller.open(); controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(controller.lastReceipt == nil && controller.errorMessage != nil && !controller.isWorking)
    }

    @Test(arguments: [HanlinAppleAccessorySetupOperation.renameAccessory, .removeAccessory])
    func rowActionsUseOnlyAnExactReturnedNativeIdentityAndDoNotAutoExecute(
        _ operation: HanlinAppleAccessorySetupOperation
    ) async throws {
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(controller.requestForAccessory(operation, identifier: "UI DTO fixture") == nil)
        #expect(controller.requestForAccessory(operation, identifier: Self.anotherID) == nil)
        let request = try #require(controller.requestForAccessory(operation, identifier: Self.accessoryID))
        #expect(request.operation == operation && request.accessoryID == Self.accessoryID)
        #expect(request.profileIDs == nil && request.timeoutSeconds == nil && calls == 1)
        controller.begin(request: request); await controller.waitForCurrentOperation()
        #expect(calls == 2)
    }

    @Test func aRedactedReceiptCannotSupplyAnAccessoryAction() async throws {
        let (session, controller) = try make(operation: { request, _ in Self.receipt(operation: request.operation) })
        controller.open(); controller.readAccessories(); await controller.waitForCurrentOperation()
        #expect(controller.requestForAccessory(.showPicker, identifier: Self.accessoryID) == nil)
        session.close()
        #expect(controller.requestForAccessory(.removeAccessory, identifier: Self.accessoryID) == nil)
    }

    @Test(arguments: ["missingProfile", "duplicateProfile", "identity", "timeout"])
    func invalidTypedActionFailsBeforeTheHost(_ defect: String) async throws {
        let request: HanlinAppleAccessorySetupRequest = switch defect {
        case "missingProfile": .init(operation: .showPicker)
        case "duplicateProfile": .init(operation: .showPicker, profileIDs: ["profile-a", "profile-a"])
        case "identity": .init(operation: .removeAccessory, accessoryID: "another accessory")
        default: .init(operation: .accessories, timeoutSeconds: .infinity)
        }
        var calls = 0
        let (_, controller) = try make(operation: { request, _ in
            calls += 1; return Self.receipt(operation: request.operation)
        })
        controller.open(); controller.begin(request: request); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.isWorking && controller.lastReceipt == nil && controller.errorMessage != nil)
    }

    @Test func passiveProfileChangesRemoveStaleSelectionsWithoutStartingWork() async throws {
        var profiles = ["profile-a", "profile-b"]; var calls = 0
        let (_, controller) = try make(capabilities: { Self.capabilities(profileIDs: profiles) },
            operation: { request, _ in calls += 1; return Self.receipt(operation: request.operation) })
        controller.open(); controller.selectProfile("profile-a", selected: true)
        controller.selectProfile("profile-b", selected: true)
        profiles = ["profile-b"]; controller.refreshAvailability()
        #expect(controller.selectedProfileIDs == ["profile-b"])
        profiles = []; controller.refreshAvailability(); await controller.waitForCurrentOperation()
        #expect(controller.selectedProfileIDs.isEmpty && !controller.canShowPicker && calls == 0)
    }

    @Test func aLaterCapabilityErrorClearsStaleProfilesWithoutDiscardingTheReceipt() async throws {
        var unavailable = false
        let (_, controller) = try make(capabilities: {
            if unavailable { throw NSError(domain: "Membership fixture", code: 2) }
            return Self.capabilities()
        }, operation: { request, _ in Self.receipt(operation: request.operation) })
        controller.open(); controller.selectProfile("profile-a", selected: true)
        controller.readAccessories(); await controller.waitForCurrentOperation()
        let expected = controller.lastReceipt
        unavailable = true; controller.refreshAvailability()
        #expect(controller.capabilities == nil && controller.selectedProfileIDs.isEmpty && controller.errorMessage != nil)
        #expect(controller.lastReceipt == expected && !controller.canRun(.accessories))
    }

    @Test func overviewNavigationKeepsTheOriginalSessionAndPlatformIdentity() throws {
        let originalRoute = try HanlinAppleBluetoothRoute.route(request: .init(operation: .scan, serviceUUIDs: ["180F"]))
        let session = NativeAppSession(appID: HanlinAppleBluetoothRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: originalRoute)
        let context = NativeAppContext(session: session)
        let view = HanlinAppleBluetoothAccessorySetupView.overview(context: context, session: session)
        #expect(view.session === session && view.context.session === session)
        #expect(view.context.initialRoute == HanlinAppleBluetoothRoute.accessorySetupOverviewRoute)
        #expect(session.initialRoute == originalRoute && context.initialRoute == originalRoute)
        #expect(view.context.platform.hostServices.context.appSessionID.rawValue == session.id.uuidString.lowercased())
    }
}

@MainActor
private final class AccessorySetupUISignal {
    private var signaled = false
    private var waiter: CheckedContinuation<Void, Never>?
    func signal() {
        signaled = true
        waiter?.resume(); waiter = nil
    }
    func wait() async {
        if signaled { return }
        await withCheckedContinuation { waiter = $0 }
    }
}

@MainActor
private final class AccessorySetupUISuspension {
    private let started = AccessorySetupUISignal()
    private var continuation: CheckedContinuation<Void, Never>?
    func value() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            started.signal()
        }
    }
    func waitUntilStarted() async { await started.wait() }
    func finish() { continuation?.resume(); continuation = nil }
}
#endif
