#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// These are original App/controller boundary tests with labelled native DTO fixtures.
/// They never create RoomCaptureSession, prompt for camera permission, touch a camera,
/// write an export or claim a physical room scan.
@MainActor
@Suite("RoomPlan original NativeApp continuation")
struct HanlinAppleRoomPlanNativeAppTests {
    private static func available(_ authorization: HanlinAppleRoomPlanCameraAuthorization = .authorized,
                                  platform: Bool = true, hardware: Bool = true, usage: Bool = true)
        -> HanlinAppleRoomPlanCapabilities {
        .init(platformSupported: platform, hardwareSupported: hardware,
              cameraAuthorization: authorization, cameraUsageDescriptionPresent: usage)
    }
    private func make(route: NativeAppRoute? = nil, overview: Bool = true,
        capabilities: HanlinAppleRoomPlanController.CapabilitiesProvider? = nil,
        camera: HanlinAppleRoomPlanController.CameraAccessOperation? = nil,
        capture: HanlinAppleRoomPlanController.CaptureOperation? = nil
    ) throws -> (NativeAppSession, HanlinAppleRoomPlanController) {
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleRoomPlanController(context: .init(session: session), overview: overview,
            capabilities: capabilities ?? { Self.available() },
            cameraAccess: camera ?? { throw HanlinAppleVisionKitRoute.Failure.unavailable },
            capture: capture ?? { _, _, _ in throw HanlinAppleVisionKitRoute.Failure.unavailable })
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }
    private static func file(_ format: HanlinAppleRoomPlanExportFormat = .nativeJSON) -> NativeUIFileReference {
        .init(virtualPath: "RoomCapture/fixture/room." + format.fileExtension, area: .documents,
              scope: .app, ownerID: HanlinAppleVisionKitRoute.appID,
              fileName: "room." + format.fileExtension, mimeType: format.contentType,
              byteCount: 6, sha256: String(repeating: "1", count: 64))
    }
    private static var room: HanlinAppleRoomPlanRoom {
        .init(identifier: "native-fixture-room", version: "1", story: "0",
              walls: [], doors: [], windows: [], openings: [], floors: [], objects: [], sections: [])
    }
    private static func receipt(
        termination: HanlinAppleRoomPlanTermination = .completed, room: HanlinAppleRoomPlanRoom? = HanlinAppleRoomPlanNativeAppTests.room,
        file: NativeUIFileReference? = nil, exportState: HanlinAppleRoomPlanExportState = .committed,
        contextError: HanlinAppleRoomPlanNativeError? = nil,
        projectionError: HanlinAppleRoomPlanNativeError? = nil, cancelled: Bool = false,
        cleanupExpired: Bool = false
    ) -> HanlinAppleRoomPlanHostResult {
        let exports: [HanlinAppleRoomPlanExportReceipt] = file.map { file in
            [.init(format: .nativeJSON, state: exportState, nativeEncodingCompleted: true,
                   commitAttempted: true, byteCount: "6", sha256: file.sha256,
                   fileURL: "file:///unused-roomplan-fixture/room.json",
                   error: .init(domain: "Fixture.Export", code: "17"))]
        } ?? []
        let native = HanlinAppleRoomPlanResult(termination: termination,
            startedAt: Date(timeIntervalSince1970: 100.125), finishedAt: Date(timeIntervalSince1970: 101.125),
            startRequested: true, nativeStartObserved: true, stopRequested: true,
            nativeEndObserved: true, nativeProcessingAccepted: true, nativeProcessingCompleted: true,
            cleanupDeadlineExpired: cleanupExpired, dismissalCompleted: !cleanupExpired,
            cancellationObserved: cancelled, room: room, exports: exports,
            nativeError: .init(domain: "Fixture.Native", code: "23"),
            contextError: contextError, projectionError: projectionError)
        let outputs: [HanlinAppleRoomPlanHostOutput] = file.map {
            [.init(format: .nativeJSON, committed: exportState == .committed, file: $0,
                   registrationError: nil, automaticRetryAllowed: false)]
        } ?? []
        return .init(nativeResult: native, hostOutputs: outputs, resultWithheld: false,
                     automaticRetryAllowed: false)
    }

    @Test(arguments: [false, true])
    func entryAndRestorationArePassive(_ routed: Bool) async throws {
        let route = routed ? try HanlinAppleVisionKitRoute.roomPlanRoute(
            request: .init(operation: .captureRoom, isCoachingEnabled: false, exportFormats: [])) : nil
        var reads = 0, permissions = 0, captures = 0
        let (session, controller) = try make(route: route, overview: !routed, capabilities: {
            reads += 1; return Self.available(.notDetermined)
        }, camera: { permissions += 1; return true }, capture: { _, _, _ in
            captures += 1; return Self.receipt()
        })
        defer { session.close() }
        controller.open(); controller.refreshAvailability()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin(); await controller.waitForCurrentOperation()
        #expect(reads == 3 && permissions == 0 && captures == 0)
        #expect(controller.canRequestCameraAccess && !controller.canOpen && controller.result == nil)
    }

    @Test(arguments: ["missing", "closed", "differentApp"])
    func originalSessionAuthorityIsRequired(_ failure: String) {
        let session = NativeAppSession(appID: failure == "differentApp" ? "fixture.other" : HanlinAppleVisionKitRoute.appID,
                                       presentationStyle: .fullScreen)
        defer { session.close() }
        if failure == "closed" { session.close() }
        let context = NativeAppContext(session: failure == "missing" ? nil : session)
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidSession) {
            try HanlinAppleRoomPlanController(context: context, overview: true, capabilities: { Self.available() })
        }
    }

    @Test(arguments: [0, 1, 2])
    func routedNilFalseEmptyAndOrderedOptionsCannotBeOverwritten(_ configuration: Int) async throws {
        let requested: HanlinAppleRoomPlanRequest = switch configuration {
        case 0: .init(operation: .captureRoom)
        case 1: .init(operation: .captureRoom, isCoachingEnabled: false, isModelEnabled: false, exportFormats: [])
        default: .init(operation: .captureRoom, isCoachingEnabled: false, isModelEnabled: true,
                       exportFormats: [.usdz, .nativeJSON], usdMode: .parametric, timeoutSeconds: 12.5)
        }
        let route = try HanlinAppleVisionKitRoute.roomPlanRoute(request: requested)
        var seen: HanlinAppleRoomPlanRequest?
        let (session, controller) = try make(route: route, overview: false, capture: { request, presentation, _ in
            try presentation.requireCurrent(); seen = request; return Self.receipt()
        })
        defer { session.close() }
        controller.open()
        controller.chooseCoaching(.enabled); controller.chooseModel(.disabled)
        controller.chooseExports(.none); controller.chooseUSDMode(.mesh); controller.setTimeoutText("1")
        #expect(controller.hasInitialRequest && !controller.canEditOptions && controller.request == requested)
        controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(seen == requested && controller.request == requested)
    }

    @Test(arguments: HanlinAppleRoomPlanController.OptionalFlag.allCases)
    func editableFlagsPreserveOmissionAndExplicitFalse(_ flag: HanlinAppleRoomPlanController.OptionalFlag) throws {
        let (session, controller) = try make(); defer { session.close() }
        controller.open(); controller.chooseCoaching(flag); controller.chooseModel(flag)
        #expect(controller.request.isCoachingEnabled == flag.value && controller.request.isModelEnabled == flag.value)
        #expect(controller.request.exportFormats == nil && controller.request.timeoutSeconds == nil)
        try controller.request.validate()
    }

    @Test(arguments: [HanlinAppleRoomPlanController.ExportChoice.systemDefault, .none, .both])
    func exportChoicesKeepNilAndEmptyDistinct(_ selection: HanlinAppleRoomPlanController.ExportChoice) throws {
        let (session, controller) = try make(); defer { session.close() }
        controller.open(); controller.chooseExports(selection)
        #expect(controller.request.exportFormats == selection.formats)
        #expect(controller.request.usdMode == nil && controller.configurationError == nil)
        try controller.request.validate()
    }

    @Test(arguments: [HanlinAppleRoomPlanController.ExportChoice.none, .nativeJSON])
    func removingUSDZClearsOnlyItsExplicitDependentMode(_ selection: HanlinAppleRoomPlanController.ExportChoice) throws {
        let (session, controller) = try make(); defer { session.close() }
        controller.open(); controller.chooseCoaching(.disabled); controller.setTimeoutText("25.5")
        controller.chooseExports(.both); controller.chooseUSDMode(.mesh)
        #expect(controller.request.usdMode == .mesh)
        controller.chooseExports(selection)
        #expect(controller.request.exportFormats == selection.formats && controller.request.usdMode == nil)
        #expect(controller.request.isCoachingEnabled == false && controller.request.timeoutSeconds == 25.5)
        controller.chooseUSDMode(.parametric)
        #expect(controller.request.usdMode == nil)
    }

    @Test(arguments: ["NaN", "inf", "-1", "0",
        String(HanlinAppleRoomPlanBudget.standard.maximumCaptureSeconds + 1), "not a number"])
    func invalidTimeoutCannotRunThePreviousValidRequest(_ invalid: String) async throws {
        var calls = 0
        let (session, controller) = try make(capture: { _, _, _ in calls += 1; return Self.receipt() })
        defer { session.close() }
        controller.open(); controller.setTimeoutText("20"); controller.setTimeoutText(invalid)
        #expect(controller.configurationError != nil && !controller.canOpen)
        controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(calls == 0)
        controller.setTimeoutText("")
        #expect(controller.configurationError == nil && controller.request.timeoutSeconds == nil && controller.canOpen)
        controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(calls == 1)
    }

    @Test(arguments: ["hidden", "background", "inactive", "closed"])
    func currentSceneGatesBothPermissionAndCapture(_ state: String) async throws {
        var permissionCalls = 0, captureCalls = 0
        for authorization in [HanlinAppleRoomPlanCameraAuthorization.notDetermined, .authorized] {
            let (session, controller) = try make(capabilities: { Self.available(authorization) },
                camera: { permissionCalls += 1; return true },
                capture: { _, _, _ in captureCalls += 1; return Self.receipt() })
            defer { session.close() }
            controller.open()
            if state == "closed" { session.close() }
            controller.presentationChanged(visible: state != "hidden", foreground: state != "background",
                                           active: state != "inactive")
            controller.requestCameraAccess(); controller.beginCapture(); await controller.waitForCurrentOperation()
            #expect(!controller.canInteract && !controller.canOpen)
        }
        #expect(permissionCalls == 0 && captureCalls == 0)
    }

    @Test(arguments: ["platform", "hardware", "declaration", "not_determined", "restricted", "denied", "unknown"])
    func nativeAvailabilityFactsGateCapture(_ missing: String) async throws {
        let authorization = HanlinAppleRoomPlanCameraAuthorization(rawValue: missing) ?? .authorized
        var calls = 0
        let (session, controller) = try make(capabilities: {
            Self.available(authorization, platform: missing != "platform",
                           hardware: missing != "hardware", usage: missing != "declaration")
        }, capture: { _, _, _ in calls += 1; return Self.receipt() })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(!controller.canOpen && calls == 0)
    }

    @Test
    func cameraPermissionIsSeparateFromCaptureAndRefreshesAfterJoin() async throws {
        var authorized = false, reads = 0, permissions = 0, captures = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); reads += 1
            return Self.available(authorized ? .authorized : .notDetermined)
        }, camera: { permissions += 1; authorized = true; return true },
            capture: { _, _, _ in captures += 1; return Self.receipt() })
        defer { session.close() }
        controller.open(); controller.requestCameraAccess(); await controller.waitForCurrentOperation()
        #expect(permissions == 1 && captures == 0 && reads == 1)
        controller.operationDidJoin()
        #expect(reads == 2 && controller.canOpen && controller.result == nil)
        controller.operationDidJoin()
        #expect(reads == 2)
    }

    @Test
    func cancelledPermissionNeverRefreshesFromItsCancelledTask() async throws {
        let gate = RoomPlanNativeAppSuspension()
        var reads = 0, granted = false
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); reads += 1
            return Self.available(granted ? .authorized : .notDetermined)
        }, camera: { await gate.value(); granted = true; return true })
        defer { gate.finish(); session.close() }
        controller.open(); controller.requestCameraAccess(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(reads == 1 && controller.capabilities == nil && controller.result == nil)
        controller.operationDidJoin()
        #expect(reads == 2 && controller.canOpen)
    }

    @Test
    func explicitCaptureSealsOneInvocationUntilItsCleanupJoins() async throws {
        let gate = RoomPlanNativeAppSuspension()
        var calls = 0
        var seen: HanlinAppleRoomPlanRequest?
        let (session, controller) = try make(capture: { request, presentation, _ in
            try presentation.requireCurrent(); calls += 1; seen = request
            await gate.value(); return Self.receipt()
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.chooseExports(.none); controller.chooseCoaching(.disabled)
        let expected = controller.request
        controller.beginCapture(); try await gate.waitUntilStarted()
        controller.chooseExports(.both); controller.chooseCoaching(.enabled); controller.beginCapture()
        #expect(calls == 1 && controller.isWorking && controller.request == expected && seen == expected)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && !controller.isWorking && controller.result != nil)
    }

    @Test(arguments: HanlinAppleRoomPlanProgressPhase.allCases)
    func onlyTheActualNativeProgressIsRetained(_ phase: HanlinAppleRoomPlanProgressPhase) async throws {
        let observed = HanlinAppleRoomPlanProgress(phase: phase,
            observedAt: Date(timeIntervalSince1970: 88.125), format: phase == .exporting ? .usdz : nil)
        let (session, controller) = try make(capture: { _, presentation, progress in
            try presentation.requireCurrent(); progress(observed); return Self.receipt()
        })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(controller.latestProgress == observed)
        #expect(controller.result?.nativeResult.termination == .completed)
    }

    @Test
    func foregroundInactiveNativeSheetDoesNotRestartOrCancelCapture() async throws {
        let gate = RoomPlanNativeAppSuspension()
        var calls = 0, cancelled = false
        let (session, controller) = try make(capture: { _, presentation, _ in
            calls += 1; await gate.value(); cancelled = Task.isCancelled
            try presentation.requireCurrent(); return Self.receipt()
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.beginCapture(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: true, active: false)
        controller.beginCapture(); controller.requestCameraAccess()
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && !cancelled && controller.result?.resultWithheld == false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(controller.canOpen && calls == 1)
    }

    @Test(arguments: ["cancel", "background", "hidden", "closed"])
    func lateNativeEffectsSurviveRevocationWithoutRestoringLocators(_ cause: String) async throws {
        let gate = RoomPlanNativeAppSuspension()
        let native = Self.receipt(file: Self.file(), cancelled: true, cleanupExpired: true)
        var calls = 0, cancelled = false, currentRejected = false
        let (session, controller) = try make(capture: { _, presentation, progress in
            calls += 1; await gate.value(); cancelled = Task.isCancelled
            do { try presentation.requireCurrent() } catch { currentRejected = true }
            progress(.init(phase: .finished)); return native
        })
        defer { gate.finish(); session.close() }
        controller.open(); controller.beginCapture(); try await gate.waitUntilStarted()
        switch cause {
        case "cancel": controller.cancelCurrentCapture()
        case "background": controller.presentationChanged(visible: true, foreground: false, active: false)
        case "hidden": controller.presentationChanged(visible: false, foreground: true, active: true)
        default: session.close(); controller.cancel()
        }
        controller.presentationChanged(visible: true, foreground: true, active: true)
        gate.finish(); await controller.waitForCurrentOperation(); controller.operationDidJoin()
        let receipt = try #require(controller.result)
        #expect(cancelled && currentRejected && calls == 1 && !controller.isWorking)
        #expect(receipt.nativeResult.termination == native.nativeResult.termination)
        #expect(receipt.nativeResult.nativeError == native.nativeResult.nativeError)
        #expect(receipt.nativeResult.cleanupDeadlineExpired && !receipt.nativeResult.dismissalCompleted)
        #expect(receipt.nativeResult.cancellationObserved && receipt.nativeResult.contextError != nil)
        #expect(receipt.resultWithheld && receipt.nativeResult.room == nil && controller.latestProgress == nil)
        #expect(receipt.nativeResult.exports.first?.state == .committed)
        #expect(receipt.nativeResult.exports.first?.byteCount == "6")
        #expect(receipt.nativeResult.exports.first?.sha256 == Self.file().sha256)
        #expect(receipt.nativeResult.exports.first?.fileURL == nil)
        #expect(receipt.hostOutputs.first?.committed == true && receipt.hostOutputs.first?.file == nil)
        #expect(!receipt.automaticRetryAllowed && !receipt.nativeResult.automaticRetryAllowed)
    }

    @Test
    func foregroundBeforeCancelledJoinRefreshesOnlyFromTheCurrentView() async throws {
        let gate = RoomPlanNativeAppSuspension()
        var reads = 0, calls = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); reads += 1; return Self.available()
        }, capture: { _, _, _ in calls += 1; await gate.value(); return Self.receipt() })
        defer { gate.finish(); session.close() }
        controller.open(); controller.beginCapture(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin()
        #expect(reads == 1 && controller.isWorking && !controller.canOpen)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(reads == 1 && controller.capabilities == nil)
        controller.operationDidJoin(); controller.operationDidJoin()
        #expect(reads == 2 && controller.canOpen && calls == 1)
    }

    @Test(arguments: ["inactive", "hidden", "closed"])
    func joinedCleanupWaitsForAVisibleActiveCurrentView(_ state: String) async throws {
        let gate = RoomPlanNativeAppSuspension()
        var reads = 0
        let (session, controller) = try make(capabilities: {
            try Task.checkCancellation(); reads += 1; return Self.available()
        }, capture: { _, _, _ in await gate.value(); return Self.receipt() })
        defer { gate.finish(); session.close() }
        controller.open(); controller.beginCapture(); try await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(); await controller.waitForCurrentOperation()
        if state == "closed" { session.close() }
        controller.presentationChanged(visible: state != "hidden", foreground: true, active: state != "inactive")
        controller.operationDidJoin()
        #expect(reads == 1 && controller.capabilities == nil)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        #expect(reads == (state == "closed" ? 1 : 2))
        #expect(controller.canOpen == (state != "closed"))
    }

    @Test(arguments: [false, true])
    func automaticPassiveFailureDoesNotReplaceTheOperationError(_ fails: Bool) async throws {
        var reads = 0
        let (session, controller) = try make(capabilities: {
            reads += 1
            if reads == 2 && fails { throw HanlinAppleRoomPlanError.unavailable("fixture") }
            return Self.available()
        }, capture: { _, _, _ in throw HanlinAppleRoomPlanError.invalidRequest("fixture") })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        let first = try #require(controller.errorMessage)
        controller.operationDidJoin(); controller.operationDidJoin()
        #expect(reads == 2 && controller.errorMessage == first)
        #expect(controller.canOpen == !fails && controller.result == nil)
        controller.refreshAvailability()
        #expect(reads == 3 && controller.errorMessage == nil && controller.canOpen)
    }

    @Test(arguments: HanlinAppleRoomPlanTermination.allCases)
    func nativeFirstOutcomeIsNeverRewrittenAsSuccess(_ termination: HanlinAppleRoomPlanTermination) async throws {
        let native = Self.receipt(termination: termination, file: Self.file(),
            projectionError: .init(domain: "Fixture.Projection", code: "5"))
        let (session, controller) = try make(capture: { _, _, _ in native })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        let receipt = try #require(controller.result)
        #expect(receipt.nativeResult == native.nativeResult && !receipt.resultWithheld)
        #expect(receipt.hostOutputs.first?.file == native.hostOutputs.first?.file)
        #expect(receipt.nativeResult.projectionError != nil && !receipt.automaticRetryAllowed)
    }

    @Test(arguments: HanlinAppleRoomPlanExportState.allCases)
    func firstContextErrorAndExportFactsSurviveLaterSessionLoss(_ state: HanlinAppleRoomPlanExportState) async throws {
        let first = HanlinAppleRoomPlanNativeError(domain: "Fixture.FirstContext", code: "9")
        let native = Self.receipt(file: Self.file(), exportState: state, contextError: first)
        let (session, controller) = try make(capture: { _, _, _ in native })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        let receipt = try #require(controller.result)
        #expect(receipt.nativeResult.contextError == first && receipt.resultWithheld)
        #expect(receipt.nativeResult.exports.first?.state == state)
        #expect(receipt.nativeResult.exports.first?.error == native.nativeResult.exports.first?.error)
        #expect(receipt.nativeResult.exports.first?.fileURL == nil && receipt.nativeResult.room == nil)
        #expect(receipt.hostOutputs.first?.file == nil)
    }

    @Test
    func mismatchedOperationCannotBecomeAVisibleCaptureResult() async throws {
        let correct = Self.receipt()
        let encoded = try JSONEncoder().encode(correct.nativeResult)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["operation"] = "capabilities"
        let malformed = try JSONDecoder().decode(HanlinAppleRoomPlanResult.self,
            from: JSONSerialization.data(withJSONObject: object))
        let wrong = HanlinAppleRoomPlanHostResult(nativeResult: malformed, hostOutputs: [],
                                                 resultWithheld: false, automaticRetryAllowed: false)
        let (session, controller) = try make(capture: { _, _, _ in wrong })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(controller.result == nil && controller.errorMessage != nil)
    }

    @Test
    func changingOptionsDoesNotDiscardAnExistingReceipt() async throws {
        let native = Self.receipt(file: Self.file())
        let (session, controller) = try make(capture: { _, _, _ in native })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        controller.chooseExports(.none); controller.chooseCoaching(.disabled)
        #expect(controller.result?.nativeResult == native.nativeResult)
        #expect(controller.result?.hostOutputs.first?.file == native.hostOutputs.first?.file)
    }

    @Test(arguments: ["path", "owner", "scope", "area", "name", "mime", "bytes", "sha"])
    func modifiedFileReferenceIsRejectedBeforeResolution(_ field: String) throws {
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID, presentationStyle: .fullScreen)
        defer { session.close() }
        let context = NativeAppContext(session: session).platform.hostServices.context
        let issued = Self.file()
        var changed = issued
        switch field {
        case "path": changed.virtualPath += ".other"
        case "owner": changed.ownerID = "fixture.other"
        case "scope": changed.scope = .shared
        case "area": changed.area = .cache
        case "name": changed.fileName = "other.json"
        case "mime": changed.mimeType = "text/plain"
        case "bytes": changed.byteCount += 1
        default: changed.sha256 = String(repeating: "2", count: 64)
        }
        #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try HanlinAppleRoomPlanController.requireOwnedFile(changed, result: Self.receipt(file: issued), context: context)
        }
    }

    @Test(arguments: ["scope", "owner", "area"])
    func returnedForeignScopeDoesNotAcquireOriginalFileAuthority(_ field: String) throws {
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID, presentationStyle: .fullScreen)
        defer { session.close() }
        let context = NativeAppContext(session: session).platform.hostServices.context
        var file = Self.file()
        switch field {
        case "scope": file.scope = .shared
        case "owner": file.ownerID = "fixture.other"
        default: file.area = .cache
        }
        #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try HanlinAppleRoomPlanController.requireOwnedFile(file, result: Self.receipt(file: file), context: context)
        }
    }

    @Test
    func exactCommittedFilePassesOnlyThePureOwnershipBoundary() throws {
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID, presentationStyle: .fullScreen)
        defer { session.close() }
        let context = NativeAppContext(session: session).platform.hostServices.context
        let file = Self.file(), result = Self.receipt(file: Self.file())
        try HanlinAppleRoomPlanController.requireOwnedFile(file, result: result, context: context)
        let withheld = result.redactingForContextFailure(HanlinAppleVisionKitRoute.Failure.invalidSession)
        #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try HanlinAppleRoomPlanController.requireOwnedFile(file, result: withheld, context: context)
        }
        #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try HanlinAppleRoomPlanController.requireOwnedFile(file,
                result: Self.receipt(file: file, exportState: .failed), context: context)
        }
        // Passing this pure boundary does not assert that the fixture path exists.
    }

    @Test(arguments: [false, true])
    func nativeCommitWithoutRegisteredFileNeverBecomesAnOpenableOutput(_ withheld: Bool) async throws {
        let saved = Self.receipt(file: Self.file())
        let registrationError = HanlinAppleRoomPlanNativeError(domain: "Fixture.FileRegistration", code: "41")
        let failedRegistration = HanlinAppleRoomPlanHostResult(nativeResult: saved.nativeResult,
            hostOutputs: [.init(format: .nativeJSON, committed: true, file: nil,
                                registrationError: registrationError, automaticRetryAllowed: false)],
            resultWithheld: false, automaticRetryAllowed: false)
        let returned = withheld
            ? failedRegistration.redactingForContextFailure(HanlinAppleVisionKitRoute.Failure.invalidSession)
            : failedRegistration
        let (session, controller) = try make(capture: { _, _, _ in returned })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        let received = try #require(controller.result)
        #expect(received.resultWithheld == withheld)
        #expect(received.nativeResult.exports.first?.state == .committed)
        #expect(received.nativeResult.exports.first?.byteCount == "6")
        #expect(received.hostOutputs.first?.committed == true && received.hostOutputs.first?.file == nil)
        #expect(received.hostOutputs.first?.registrationError == (withheld ? nil : registrationError))
        #expect(received.nativeResult.nativeError == returned.nativeResult.nativeError)
        await #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try await controller.verifiedFileURL(Self.file())
        }
    }

    @Test
    func noReceiptCannotOpenAnyFile() async throws {
        let (session, controller) = try make(); defer { session.close() }
        controller.open()
        await #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try await controller.verifiedFileURL(Self.file())
        }
    }

    @Test(arguments: [
        #"{"operation":"capabilities"}"#,
        #"{"operation":"capture_room","isModelEnabled":null}"#,
        #"{"operation":"capture_room","context":{"canPresentUI":true}}"#
    ])
    func malformedRoomRouteFailsAtTheActualController(_ json: String) {
        let route = NativeAppRoute(appID: HanlinAppleVisionKitRoute.appID,
            screen: HanlinAppleVisionKitRoute.roomPlanScreen, payload: .dictionary(["requestJSON": json]))
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID,
                                       presentationStyle: .fullScreen, initialRoute: route)
        defer { session.close() }
        #expect(HanlinAppleVisionKitRoute.isRoomPlanRoute(route))
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidRoute) {
            try HanlinAppleRoomPlanController(context: .init(session: session), capabilities: { Self.available() })
        }
    }

    @Test(arguments: [false, true])
    func missingAndObservedEmptyGeometryRemainDistinct(_ observed: Bool) async throws {
        let native = Self.receipt(room: observed ? Self.room : nil)
        let (session, controller) = try make(capture: { _, _, _ in native })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect((controller.result?.nativeResult.room != nil) == observed)
        #expect(controller.result?.nativeResult.room?.coordinateSpace == (observed ? "native_ar_world_column_major" : nil))
        if observed { #expect(controller.result?.nativeResult.room?.walls.isEmpty == true) }
        else { #expect(controller.result?.nativeResult.room == nil) }
    }

    @Test
    func thrownFailureDoesNotFabricateNativeCompletion() async throws {
        let (session, controller) = try make(capture: { _, _, _ in throw HanlinAppleRoomPlanError.unavailable("fixture") })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        #expect(controller.result == nil && controller.latestProgress == nil && controller.errorMessage != nil)
        #expect(!controller.isWorking)
    }

    @Test
    func aRedactedResultCannotReappearAfterAvailabilityRestoration() async throws {
        let (session, controller) = try make(capture: { _, _, _ in Self.receipt(file: Self.file()) })
        defer { session.close() }
        controller.open(); controller.beginCapture(); await controller.waitForCurrentOperation()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        controller.operationDidJoin(); controller.refreshAvailability()
        let result = try #require(controller.result)
        #expect(controller.canOpen && result.resultWithheld && result.nativeResult.room == nil)
        #expect(result.nativeResult.exports.first?.fileURL == nil && result.hostOutputs.first?.file == nil)
        #expect(result.hostOutputs.first?.committed == true)
    }
}

/// A controlled late native DTO return. Waiting for entry is bounded; every test
/// releases only its own continuation and closes its original session in defer.
@MainActor
private final class RoomPlanNativeAppSuspension {
    private var continuation: CheckedContinuation<Void, Never>?
    func value() async { await withCheckedContinuation { continuation = $0 } }
    func waitUntilStarted() async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(5))
        while continuation == nil && clock.now < deadline {
            try Task.checkCancellation()
            await Task.yield()
        }
        try #require(continuation != nil, "The original capture did not reach its fixture within five seconds")
    }
    func finish() {
        let waiting = continuation; continuation = nil; waiting?.resume()
    }
}
#endif
