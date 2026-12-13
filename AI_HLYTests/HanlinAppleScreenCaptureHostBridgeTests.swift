import Foundation
import Testing
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original screen capture host ownership and native UI boundaries", .serialized)
@MainActor
struct HanlinAppleScreenCaptureHostBridgeTests {
    private func agent() throws -> HanlinHostCallContext {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "screen-host-tests", account: UUID().uuidString,
                workspace: "native-screen", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        return .forAgent(session: session, profileID: nil, temporary: true)
    }

    @Test func originalOwnerSurvivesRuntimeChangesButNotSessionOrWorkspaceChanges() throws {
        let context = try agent()
        let original = try HanlinSystemServicesBroker.screenCaptureOwnerID(context)
        let nextRuntime = HanlinHostCallContext.$current.withValue(context) {
            HanlinHostCallContext.forAgent(runtimeSessionID: try! .init(validating: UUID().uuidString.lowercased()))
        }
        #expect(context.runtimeSessionID != nextRuntime.runtimeSessionID)
        #expect(try HanlinSystemServicesBroker.screenCaptureOwnerID(nextRuntime) == original)
        #expect(try HanlinSystemServicesBroker.screenCaptureOwnerID(agent()) != original)
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.screenCaptureOwnerID(.forAgent())
        }
        let app = try HanlinAppID(validating: "screen-owner-tests")
        let first = HanlinHostCallContext.forMiniApp(appID: app, origin: .system, capabilities: ["screen_capture"], canPresentUI: true)
        let second = HanlinHostCallContext.forMiniApp(appID: app, origin: .system, capabilities: ["screen_capture"], canPresentUI: true)
        #expect(try HanlinSystemServicesBroker.screenCaptureOwnerID(first) != HanlinSystemServicesBroker.screenCaptureOwnerID(second))
    }

    @Test func headlessOriginalAgentCannotPresentAndDoesNotAcquireNativeCapture() async throws {
        let context = try agent()
        let before = try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: .capabilities), ownerID: "screen-host-boundary")
        #expect(!context.canPresentUI)
        #expect(throws: (any Error).self) { try HanlinAppleScreenCapturePresentation(current: { context }) }
        let request = try HanlinScreenCaptureRequest.decode(#"{"operation":"request_selection","source":"fullDisplay"}"#)
        let broker = HanlinSystemServicesBroker()
        await #expect(throws: (any Error).self) { try await broker.executeScreenCaptureRequest(request, context: context) }
        let response = try AppleNativeTool.screenCaptureSessionRequired(request)
        #expect(response.outcome == .rejectedByAvailability)
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(response.modelText.utf8), limits: .unbounded)
        guard case let .object(object) = value else { Issue.record("Expected structured continuation response"); return }
        #expect(object["operationExecuted"] == .bool(false))
        #expect(object["continuationScope"] == .string("nativeApplicationSession"))
        #expect(response.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute })
        #expect(!response.uiBlocks.flatMap(\.actions).contains { $0.type == .nativeAppAction })
        let after = try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: .capabilities), ownerID: "screen-host-boundary")
        #expect(before.status.sessionID == after.status.sessionID && before.status.phase == after.status.phase)
    }

    @Test func originalRoutePreservesChoicesAndRejectsSessionAndOwnerSmuggling() throws {
        let request = try HanlinScreenCaptureRequest.decode(#"{"operation":"request_selection","source":"fullDisplay","backend":"screenCaptureKit","capturesAudio":false,"samplingIntervalSeconds":0,"width":640,"height":480}"#)
        let route = try HanlinAppleScreenCaptureRoute.route(request: request)
        let decoded = try #require(try HanlinAppleScreenCaptureRoute.request(from: route))
        #expect(decoded.source == .fullDisplay && decoded.capturesAudio == false)
        #expect(decoded.samplingIntervalSeconds == 0 && decoded.width == 640 && decoded.height == 480)
        #expect(throws: (any Error).self) {
            try HanlinAppleScreenCaptureRoute.route(request: .init(operation: .stop, sessionID: UUID()))
        }
        let forged = NativeAppRoute(appID: HanlinAppleScreenCaptureRoute.appID, screen: HanlinAppleScreenCaptureRoute.screen,
            payload: .dictionary(["request": try HanlinSystemServicesBroker.screenCaptureJSON(request), "ownerID": "another-session"]))
        #expect(throws: (any Error).self) { try HanlinAppleScreenCaptureRoute.request(from: forged) }
        let embedded = NativeAppRoute(appID: HanlinAppleScreenCaptureRoute.appID, screen: HanlinAppleScreenCaptureRoute.screen,
            payload: .dictionary(["request": #"{"operation":"request_selection","source":"fullDisplay","ownerID":"another-session"}"#]))
        #expect(throws: (any Error).self) { try HanlinAppleScreenCaptureRoute.request(from: embedded) }
    }

    @Test func composerExplicitFalseAndSourceOverrideModelWithoutLeakingIntoOtherOperations() throws {
        try AppleNativeTool.screenCaptureComposer.validateDefinition()
        let configuration = try HanlinJSONValue.decodeCanonicalJSON(Data(#"{"source":"currentApplication","backend":"replayKit","capturesAudio":false,"showsMicrophoneControl":false,"allowsBackgroundCapture":false,"samplingIntervalSeconds":0}"#.utf8), limits: .unbounded)
        var parameters: HanlinObject<HanlinJSONValue> = ["source": .string("fullDisplay"), "capturesAudio": .bool(true)]
        try AppleNativeTool.applyScreenCaptureComposer(configuration, operationID: "screen_capture.request_selection", parameters: &parameters)
        let request = try AppleNativeTool.screenCaptureRequest(operationID: "screen_capture.request_selection", parameters: parameters)
        #expect(request.source == .currentApplication && request.backend == .replayKit && request.capturesAudio == false)
        #expect(request.samplingIntervalSeconds == 0 && request.showsMicrophoneControl == false)
        var stop: HanlinObject<HanlinJSONValue> = ["sessionID": .string(UUID().uuidString)]
        try AppleNativeTool.applyScreenCaptureComposer(configuration, operationID: "screen_capture.stop", parameters: &stop)
        #expect(Set(stop.keys) == ["sessionID"])
        #expect(throws: (any Error).self) {
            try AppleNativeTool.screenCaptureRequest(operationID: "screen_capture.stop", parameters: ["operation": .string("cancel")])
        }
    }

    @Test func failedNativeRecordingStartReleasesOnlyItsOriginalOutputReservation() async throws {
        let context = try agent(), broker = HanlinSystemServicesBroker()
        await #expect(throws: (any Error).self) {
            try await broker.executeScreenCaptureRequest(.init(operation: .startRecording, sessionID: UUID()), context: context)
        }
        #expect(await broker.screenCaptureRecordingLease == nil)
        let directory = try await HanlinFileService.physicalURL(for: "AppleOutputs", area: .documents,
            scope: context.storageScope, context: context)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(files.isEmpty)
    }

    @Test func originalMiniAppSessionRevokesTrustedPresentationWithoutRouteAuthority() throws {
        let session = NativeAppSession(appID: HanlinAppleScreenCaptureRoute.appID, presentationStyle: .fullScreen)
        let context = NativeAppContext(localeIdentifier: "en", session: session)
        let host = context.platform.hostServices
        let presentation = try HanlinAppleScreenCapturePresentation {
            guard !session.isClosed else { throw HanlinAppleScreenCaptureRoute.Failure.invalidSession }
            return host.context
        }
        let controller = try HanlinAppleScreenCaptureController(context: context, trustedPresentation: presentation)
        #expect(controller.result == nil && controller.outputs.isEmpty && controller.canSelect)
        #expect(try presentation.requireContext().appSessionID.rawValue == session.id.uuidString.lowercased())
        session.close()
        #expect(throws: (any Error).self) { try presentation.requireContext() }
        #expect(throws: (any Error).self) { try HanlinAppleScreenCaptureController(context: context) }
    }

    @Test func originalAdaptersExposeRealCapabilityInspectionWithoutOpeningPicker() async throws {
        let app = try HanlinAppID(validating: "screen-capabilities-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: app)
        let json = try await swift.invokeApple(operationID: "screen_capture.capabilities")
        let response = try JSONDecoder().decode(HanlinScreenCaptureResult.self, from: Data(json.utf8))
        let capabilities = try #require(response.capabilities)
        #expect(response.operation == .capabilities && response.status.sessionID == nil)
        #if targetEnvironment(simulator)
        #expect(capabilities.simulator && !capabilities.screenCaptureKitAvailable && !capabilities.replayKitAvailable)
        #endif
        let expo = ExpoHostServicesAdapter(appID: app, grantedCapabilities: ["screen_capture"])
        let expoJSON = try await expo.invoke(operation: "apple.invoke", payloadJSON: #"{"operationID":"screen_capture.capabilities"}"#)
        let expoResponse = try JSONDecoder().decode(HanlinScreenCaptureResult.self, from: Data(expoJSON.utf8))
        #expect(expoResponse.capabilities?.screenCaptureKitCompiled == capabilities.screenCaptureKitCompiled)
        let native = NativeScriptHostServicesAdapter(appID: app, grantedCapabilities: ["screen_capture"])
        let nativeJSON: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "screen_capture",
                payloadJSON: #"{"operationID":"screen_capture.capabilities"}"#) { result, error in
                if let result { continuation.resume(returning: result) }
                else { continuation.resume(throwing: NSError(domain: "ScreenHostTests", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "Missing capability response"])) }
            }
        }
        #expect(try JSONDecoder().decode(HanlinScreenCaptureResult.self, from: Data(nativeJSON.utf8)).capabilities?.simulator == capabilities.simulator)
    }
}
