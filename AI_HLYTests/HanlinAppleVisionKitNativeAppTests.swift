#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Original NativeAppSession and immutable native DTOs exercise UI admission and
/// lifecycle. Injected operations never create a camera, prompt TCC or fabricate a scan.
@MainActor
@Suite("VisionKit original NativeApp continuation")
struct HanlinAppleVisionKitNativeAppTests {
    private static func capabilities(_ authorization: HanlinAppleVisionKitCameraAuthorization = .authorized)
        throws -> HanlinAppleVisionKitCapabilities {
        let object: [String: Any] = [
            "operation": "capabilities", "documentCameraSupported": true,
            "dataScannerSupported": true, "dataScannerAvailable": true,
            "cameraAuthorization": authorization.rawValue,
            "supportedTextRecognitionLanguages": ["en-US"],
            "supportedBarcodeSymbologies": ["QR"],
            "documentCameraHasNativePageLimit": false,
            "requiresExplicitPresentation": true, "liveScannerRequiresExplicitStart": true
        ]
        return try JSONDecoder().decode(HanlinAppleVisionKitCapabilities.self,
            from: JSONSerialization.data(withJSONObject: object))
    }

    private func make(route: NativeAppRoute? = nil,
        capabilities: HanlinAppleVisionKitController.CapabilitiesProvider? = nil,
        cameraAccess: HanlinAppleVisionKitController.CameraAccessOperation? = nil,
        document: HanlinAppleVisionKitController.DocumentOperation? = nil,
        data: HanlinAppleVisionKitController.DataOperation? = nil
    ) throws -> (NativeAppSession, HanlinAppleVisionKitController) {
        let session = NativeAppSession(appID: HanlinAppleVisionKitRoute.appID,
            presentationStyle: .fullScreen, initialRoute: route)
        let controller = try HanlinAppleVisionKitController(context: .init(session: session),
            capabilities: capabilities ?? { try Self.capabilities() },
            cameraAccess: cameraAccess ?? { throw HanlinAppleVisionKitRoute.Failure.unavailable },
            document: document ?? { _, _ in throw HanlinAppleVisionKitRoute.Failure.unavailable },
            data: data ?? { _, _, _ in throw HanlinAppleVisionKitRoute.Failure.unavailable })
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return (session, controller)
    }

    private static func emptyDataResult(received: Bool) throws -> HanlinAppleVisionKitDataResult {
        let snapshot = #"{"sequence":1,"coordinateSpace":"scannerViewPoints","viewport":{"x":0,"y":0,"width":100,"height":80},"nativeItemCount":0,"omittedItemCount":0,"isIncomplete":false,"limits":[],"items":[]}"#
        let json = #"{"operation":"scan_data","nativeDidStart":true,"nativeSnapshotReceived":"#
            + (received ? "true" : "false") + (received ? #","snapshot":"# + snapshot : "") + "}"
        return try JSONDecoder().decode(HanlinAppleVisionKitDataResult.self, from: Data(json.utf8))
    }

    @Test func exactDocumentAndDataRoutesPreserveNativeChoices() throws {
        let document = HanlinAppleVisionKitRoute.Request.document(
            .init(output: .pdf, imageFormat: .jpeg, imageCompressionQuality: 0.8))
        let documentRoute = try HanlinAppleVisionKitRoute.route(request: document)
        #expect(documentRoute.appID == "hanlin.apple.visionkit" && documentRoute.screen == "scan")
        #expect(Set(documentRoute.payload.values.keys) == ["requestJSON"])
        guard case .document(let decoded)? = try HanlinAppleVisionKitRoute.request(from: documentRoute) else {
            Issue.record("The document route lost its native request"); return
        }
        #expect(decoded.output == .pdf && decoded.imageCompressionQuality == 0.8)
        let data = HanlinAppleVisionKitRoute.Request.data(.init(dataTypes: [.text],
            textLanguages: ["he", "en-US"], qualityLevel: .accurate,
            recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false))
        let dataRoute = try HanlinAppleVisionKitRoute.route(request: data)
        guard case .data(let scanned)? = try HanlinAppleVisionKitRoute.request(from: dataRoute) else {
            Issue.record("The data route lost its native request"); return
        }
        #expect(scanned.dataTypes == [.text] && scanned.textLanguages == ["he", "en-US"])
        #expect(scanned.qualityLevel == .accurate && scanned.recognizesMultipleItems == false)
        #expect(scanned.isHighFrameRateTrackingEnabled == false)
    }

    @Test(arguments: ["context", "userGesturePresent", "fileURL", "appSessionID"])
    func routeMetadataCannotSupplyAuthority(_ field: String) throws {
        let route = NativeAppRoute(appID: HanlinAppleVisionKitRoute.appID,
            screen: HanlinAppleVisionKitRoute.screen, payload: .dictionary([
                "requestJSON": try HanlinAppleVisionKitRoute.Request.document(.init()).encodedJSON(),
                field: "untrusted"
            ]))
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidRoute) {
            try HanlinAppleVisionKitRoute.request(from: route)
        }
    }

    @Test(arguments: [
        #"{"operation":"capabilities"}"#,
        #"{"operation":"scan_document","output":null}"#,
        #"{"operation":"scan_data","context":{"canPresentUI":true}}"#,
        #"{"operation":"scan_document","outputURL":"/private/untrusted.pdf"}"#
    ])
    func routeUsesOriginalClosedNativeDecoder(_ json: String) {
        let route = NativeAppRoute(appID: HanlinAppleVisionKitRoute.appID,
            screen: HanlinAppleVisionKitRoute.screen, payload: .dictionary(["requestJSON": json]))
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidRoute) {
            try HanlinAppleVisionKitRoute.request(from: route)
        }
    }

    @Test func routeUsesOriginalUTF8BudgetBeforeDecoding() {
        let oversized = String(repeating: "א", count: HanlinAppleVisionKitBudget.standard.maximumRequestBytes / 2 + 1)
        #expect(oversized.utf8.count > HanlinAppleVisionKitBudget.standard.maximumRequestBytes)
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidRoute) {
            try HanlinAppleVisionKitRoute.Request.decode(oversized)
        }
    }

    @Test func launchAndRefreshRemainPassiveEvenWithoutCameraPermission() async throws {
        var reads = 0, permissionCalls = 0, scanCalls = 0
        let (_, controller) = try make(capabilities: {
            reads += 1
            return try Self.capabilities(.notDetermined)
        }, cameraAccess: { permissionCalls += 1; return true }, document: { _, _ in
            scanCalls += 1; throw HanlinAppleVisionKitRoute.Failure.unavailable
        })
        controller.open(); controller.refreshAvailability()
        await controller.waitForCurrentOperation()
        #expect(reads == 2 && permissionCalls == 0 && scanCalls == 0)
        #expect(controller.canRequestCameraAccess && !controller.canOpen)
        #expect(controller.documentResult == nil && controller.latestSnapshot == nil)
    }

    @Test func explicitPermissionActionRefreshesButNeverOpensTheScanner() async throws {
        var authorized = false, permissionCalls = 0, scanCalls = 0
        let (_, controller) = try make(capabilities: {
            try Self.capabilities(authorized ? .authorized : .notDetermined)
        }, cameraAccess: {
            permissionCalls += 1; authorized = true; return true
        }, document: { _, _ in
            scanCalls += 1; throw HanlinAppleVisionKitRoute.Failure.unavailable
        })
        controller.open()
        controller.requestCameraAccess()
        await controller.waitForCurrentOperation()
        #expect(permissionCalls == 1 && scanCalls == 0)
        #expect(controller.capabilities?.cameraAuthorization == .authorized && controller.canOpen)
        controller.refreshAvailability()
        #expect(permissionCalls == 1 && scanCalls == 0)
    }

    @Test func explicitOpenAdmitsOnlyOneInvocationAndSealsItsRequest() async throws {
        let gate = VisionKitNativeAppSuspension()
        var calls = 0
        let (_, controller) = try make(document: { request, presentation in
            calls += 1
            try presentation.requireCurrent()
            #expect(request.output == .pdf)
            await gate.value()
            throw HanlinAppleVisionKitRoute.Failure.unavailable
        })
        controller.open(); controller.chooseDocumentOutput(.pdf); controller.beginScan()
        await gate.waitUntilStarted()
        controller.chooseDocumentOutput(.images); controller.beginScan()
        #expect(calls == 1 && controller.isWorking && controller.documentOutput == .pdf)
        gate.finish(); await controller.waitForCurrentOperation()
        #expect(calls == 1 && !controller.isWorking)
    }

    @Test(arguments: ["hidden", "background", "inactive"])
    func noninteractiveSceneCannotOpenOrRequestPermission(_ state: String) async throws {
        var permissionCalls = 0, scanCalls = 0
        let (_, controller) = try make(capabilities: { try Self.capabilities(.notDetermined) },
            cameraAccess: { permissionCalls += 1; return true }, document: { _, _ in
                scanCalls += 1; throw HanlinAppleVisionKitRoute.Failure.unavailable
            })
        controller.open()
        controller.presentationChanged(visible: state != "hidden", foreground: state != "background",
                                       active: state == "hidden")
        controller.requestCameraAccess(); controller.beginScan()
        await controller.waitForCurrentOperation()
        #expect(permissionCalls == 0 && scanCalls == 0)
    }

    @Test(arguments: [HanlinAppleVisionKitCameraAuthorization.notDetermined, .denied, .restricted])
    func unavailablePermissionNeverStartsScanning(_ authorization: HanlinAppleVisionKitCameraAuthorization) async throws {
        var calls = 0
        let (_, controller) = try make(capabilities: { try Self.capabilities(authorization) },
            document: { _, _ in calls += 1; throw HanlinAppleVisionKitRoute.Failure.unavailable })
        controller.open(); controller.beginScan(); await controller.waitForCurrentOperation()
        #expect(calls == 0 && !controller.canOpen)
    }

    @Test func backgroundRevocationCannotBecomeCurrentAgainOnForeground() async throws {
        let gate = VisionKitNativeAppSuspension()
        var calls = 0, cancelled = false, rejectedCurrent = false
        let completed = try Self.emptyDataResult(received: true)
        let (_, controller) = try make(data: { _, presentation, progress in
            calls += 1
            await gate.value()
            cancelled = Task.isCancelled
            do { try presentation.requireCurrent() }
            catch { rejectedCurrent = true }
            // A late callback/result must remain rejected even if a producer
            // finishes during foreground restoration before its cancellation joins.
            if let snapshot = completed.snapshot { progress(snapshot) }
            return completed
        })
        controller.open(); controller.chooseMode(.data); controller.beginScan()
        await gate.waitUntilStarted()
        controller.presentationChanged(visible: true, foreground: false, active: false)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        gate.finish(); await controller.waitForCurrentOperation()
        controller.open()
        #expect(cancelled && rejectedCurrent && calls == 1)
        #expect(controller.dataResult == nil && controller.latestSnapshot == nil && !controller.isWorking)
    }

    @Test func closingTheOriginalSessionCancelsAndInvalidatesItsInvocation() async throws {
        let gate = VisionKitNativeAppSuspension()
        var cancelled = false
        let (session, controller) = try make(document: { _, presentation in
            await gate.value()
            cancelled = Task.isCancelled
            #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidSession) { try presentation.requireCurrent() }
            throw CancellationError()
        })
        controller.open(); controller.beginScan(); await gate.waitUntilStarted()
        session.close(); gate.finish(); await controller.waitForCurrentOperation()
        #expect(cancelled && !controller.canInteract && controller.documentResult == nil)
        #expect(throws: HanlinAppleVisionKitRoute.Failure.invalidSession) {
            try HanlinAppleVisionKitController(context: .init(session: session))
        }
    }

    @Test func explicitRouteOptionsCannotBeReplacedByTheGenericChooser() throws {
        let route = try HanlinAppleVisionKitRoute.route(request: .data(.init(dataTypes: [.barcode],
            barcodeSymbologies: ["QR"], qualityLevel: .fast, recognizesMultipleItems: false)))
        let (_, controller) = try make(route: route)
        controller.open(); controller.chooseMode(.document); controller.chooseDocumentOutput(.pdf)
        guard case .data(let value) = controller.request else {
            Issue.record("A generic chooser replaced an immutable route request"); return
        }
        #expect(value.dataTypes == [.barcode] && value.qualityLevel == .fast && value.recognizesMultipleItems == false)
        #expect(controller.mode == .data && controller.hasInitialRequest)
    }

    @Test(arguments: [false, true])
    func nativeNoSnapshotAndObservedEmptySnapshotRemainDistinct(_ received: Bool) async throws {
        let expected = try Self.emptyDataResult(received: received)
        let (_, controller) = try make(data: { _, presentation, progress in
            try presentation.requireCurrent()
            if let snapshot = expected.snapshot { progress(snapshot) }
            return expected
        })
        controller.open(); controller.chooseMode(.data); controller.beginScan()
        await controller.waitForCurrentOperation()
        #expect(controller.dataResult?.nativeSnapshotReceived == received)
        #expect((controller.latestSnapshot != nil) == received)
        #expect(controller.latestSnapshot?.coordinateSpace == (received ? "scannerViewPoints" : nil))
    }

    @Test func unrelatedFileReferenceCannotBePreviewedWithoutAnOriginalReceipt() async throws {
        let (_, controller) = try make()
        controller.open()
        let file = NativeUIFileReference(virtualPath: "AppleScans/other/page-1.png", area: .documents,
            scope: .app, ownerID: HanlinAppleVisionKitRoute.appID, fileName: "page-1.png",
            mimeType: "image/png", byteCount: 1, sha256: String(repeating: "0", count: 64))
        await #expect(throws: HanlinAppleVisionKitRoute.Failure.outputNotOwned) {
            try await controller.verifiedFileURL(file)
        }
    }

    @Test func registrationUsesOriginalCameraReadAndFileWriteSemantics() {
        let descriptor = HanlinAppleVisionKitRegistration().descriptor
        #expect(descriptor.capabilities.first(where: { $0.id.rawValue == "camera" })?.risk == .sensitiveRead)
        #expect(descriptor.capabilities.first(where: { $0.id.rawValue == "camera" })?.requiresSystemAuthorization == true)
        #expect(descriptor.capabilities.first(where: { $0.id.rawValue == "files" })?.risk == .write)
        #expect(HanlinAppleVisionKitNativeAppModule().manifest.areAssistantToolsEnabledByDefault == false)
    }
}

@MainActor
private final class VisionKitNativeAppSuspension {
    private var continuation: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    func value() async {
        await withCheckedContinuation {
            continuation = $0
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
