#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// These are original-controller/route/lifetime unit fixtures. They do not prove
/// PhotoKit authorization, iCloud download, QuickLook or visual acceptance.
@MainActor
@Suite("Photos native route and original UI session lifetime")
struct HanlinApplePhotosUITests {
    private func session() -> NativeAppSession {
        .init(appID: HanlinApplePhotosRoute.appID, presentationStyle: .fullScreen)
    }

    @Test func routePreservesOpaqueIdentifierAndContainsNoOwnerOrAuthority() throws {
        let identifier = "opaque-asset/L0/001"
        let route = HanlinApplePhotosRoute.route(assetID: identifier)
        #expect(route.appID == HanlinApplePhotosRoute.appID && route.screen == "asset")
        #expect(route.payload.values == ["identifier": identifier])
        #expect(try HanlinApplePhotosRoute.assetID(from: route) == identifier)
        let launch = NativeAppRouter().launchRequest(route: route, presentationStyle: .fullScreen)
        #expect(launch.initialRoute == route)
        #expect(try HanlinApplePhotosRoute.assetID(from: nil) == nil)
        for invalid in [
            NativeAppRoute(appID: "other", screen: "asset", payload: route.payload),
            NativeAppRoute(appID: route.appID, screen: "other", payload: route.payload),
            NativeAppRoute(appID: route.appID, screen: "asset"),
            NativeAppRoute(appID: route.appID, screen: "asset", payload: .dictionary(["identifier": ""])),
            NativeAppRoute(appID: route.appID, screen: "asset", payload: .dictionary(["identifier": "\0"])),
            NativeAppRoute(appID: route.appID, screen: "asset", payload: .dictionary(["identifier": identifier, "owner": "other"]))
        ] {
            #expect(throws: HanlinApplePhotosRoute.Failure.self) { try HanlinApplePhotosRoute.assetID(from: invalid) }
        }
    }

    @Test func platformServicesCaptureActualDistinctNativeAppSessions() throws {
        let first = session(), second = session()
        let firstContext = NativeAppContext(session: first), secondContext = NativeAppContext(session: second)
        let firstHost = firstContext.platform.hostServices.context, secondHost = secondContext.platform.hostServices.context
        #expect(firstHost.appSessionID.rawValue == first.id.uuidString.lowercased())
        #expect(secondHost.appSessionID.rawValue == second.id.uuidString.lowercased())
        #expect(firstHost.appSessionID != secondHost.appSessionID)
        #expect(firstContext.platform.hostServices.context.appSessionID == firstHost.appSessionID)
        #expect(firstHost.appID?.rawValue == HanlinApplePhotosRoute.appID)
        _ = try HanlinApplePhotosController(context: firstContext)
        first.close()
        #expect(throws: HanlinApplePhotosRoute.Failure.self) {
            try HanlinApplePhotosController(context: firstContext)
        }
        #expect(throws: HanlinApplePhotosRoute.Failure.self) {
            try HanlinApplePhotosController(context: .init())
        }
    }

    @Test func lateClosedSessionResponseCannotEnterTheNextSession() async throws {
        let first = session(), second = session(), gate = SuspendedPhotoOperation()
        let old = try HanlinApplePhotosController(context: .init(session: first), operation: gate.invoke)
        let current = try HanlinApplePhotosController(context: .init(session: second)) { request in
            .init(operation: request.operation, authorizationStatus: "authorized")
        }
        old.authorize(options: .init())
        await gate.waitUntilStarted()
        first.close()
        current.authorize(options: .init())
        await current.waitForCurrentOperation()
        #expect(current.authorizationStatus == "authorized")
        gate.finish(status: "limited")
        await old.waitForCurrentOperation()
        #expect(old.authorizationStatus == nil)
        #expect(current.authorizationStatus == "authorized")
        #expect(!old.isWorking && !current.isWorking)
    }

    @Test func cancelledNativeSessionDiscardsAReplyEvenWhenCompletionArrivesLater() async throws {
        let original = session(), gate = SuspendedPhotoOperation()
        let controller = try HanlinApplePhotosController(context: .init(session: original), operation: gate.invoke)
        controller.authorize(options: .init())
        await gate.waitUntilStarted()
        original.cancelAllTasks()
        gate.finish(status: "limited")
        await controller.waitForCurrentOperation()
        #expect(controller.authorizationStatus == nil && !controller.isWorking)
        #expect(controller.previewURL == nil && controller.sharingFile == nil)
        original.close()
    }

    @Test func originalCatalogHasOnePhotosSurfaceAndSupportedCapabilityProjection() throws {
        BuiltinCanonicalRegistrations.ensureRegistered()
        let id = try HanlinAppID(validating: HanlinApplePhotosRoute.appID)
        let original = try #require(NativeAppRegistry.shared.module(id: id.rawValue))
        let provider = try #require(HanlinCompiledMiniAppRegistry.shared.provider(for: id))
        try provider.descriptor.validate()
        #expect(original.manifest.entryPoints == [.fullApp])
        #expect(original.canonicalRegistration?.appID == provider.appID)
        #expect(provider.descriptor.tools.isEmpty)
        let projection = original.capabilityProjection(context: .init())
        #expect(!projection.hasUnsupportedCapabilities)
        #expect(Set(projection.supportedRequests.map(\.capability)) == [.photos, .filesWrite])
    }

    @Test func originalBytesMustMatchMetadataAndFilenameCannotSelectAPath() throws {
        let bytes = Data("actual native byte fixture".utf8)
        var values: [String: Any] = ["assetID": "id", "filename": "../../foreign.jpg",
            "contentType": "public.jpeg", "dataBase64": bytes.base64EncodedString(),
            "byteCount": bytes.count, "metadataStripped": false]
        func artifact() throws -> HanlinPhotosArtifact {
            try JSONDecoder().decode(HanlinPhotosArtifact.self, from: JSONSerialization.data(withJSONObject: values))
        }
        let original = try artifact()
        #expect(try HanlinApplePhotosController.artifactData(original) == bytes)
        let name = HanlinApplePhotosController.fileName(original)
        #expect(name.hasPrefix("photo.") && !name.contains("/") && !name.contains(".."))
        values["byteCount"] = bytes.count + 1
        #expect(throws: HanlinApplePhotosRoute.Failure.self) {
            try HanlinApplePhotosController.artifactData(artifact())
        }
    }
}

@MainActor
private final class SuspendedPhotoOperation {
    private var request: HanlinPhotosOperationRequest?
    private var continuation: CheckedContinuation<HanlinPhotosOperationResult, Never>?
    private var startWaiter: CheckedContinuation<Void, Never>?

    func invoke(_ request: HanlinPhotosOperationRequest) async throws -> HanlinPhotosOperationResult {
        self.request = request
        startWaiter?.resume(); startWaiter = nil
        // Intentionally emulate a native callback which cannot retract a queued
        // completion. The production controller must reject it after cancellation.
        return await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilStarted() async {
        if request != nil { return }
        await withCheckedContinuation { startWaiter = $0 }
    }

    func finish(status: String) {
        guard let request else { Issue.record("Native fixture was never called"); return }
        continuation?.resume(returning: .init(operation: request.operation, authorizationStatus: status))
        continuation = nil
    }
}
#endif
