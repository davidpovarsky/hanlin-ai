#if canImport(MusicKit)
import Foundation
import MusicKit
import HanlinScriptDeviceServices
import Testing

#if canImport(AI_Hanlin)
import HanlinPlatformContracts
@testable import AI_Hanlin
#endif

/// These cases use the original MusicKit status constants and canonical result
/// DTOs. They do not request account access or claim a live subscription.
@MainActor
@Suite("Apple Music native access presentation receipts")
struct HanlinAppleMusicAccessStateTests {
    @Test(arguments: [
        MusicAuthorization.Status.notDetermined.rawValue,
        MusicAuthorization.Status.authorized.rawValue,
        MusicAuthorization.Status.denied.rawValue,
        MusicAuthorization.Status.restricted.rawValue,
        "future-authorization-status"
    ])
    func nativeStatusDoesNotInventPermission(_ raw: String) throws {
        var state = HanlinAppleMusicAccessState()
        try state.apply(musicAccessResult(.authorizationStatus, raw), for: .authorizationStatus)
        #expect(state.authorizationStatus == raw)
        #expect(state.canReadSubscription == (raw == MusicAuthorization.Status.authorized.rawValue))
        #expect(state.canRequestAuthorization == (raw == MusicAuthorization.Status.notDetermined.rawValue))
        #expect(state.authorizationRequestReceipt == nil && state.subscription == nil)
    }

    @Test(arguments: [
        MusicAuthorization.Status.notDetermined.rawValue,
        MusicAuthorization.Status.denied.rawValue,
        MusicAuthorization.Status.restricted.rawValue,
        "future-authorization-status"
    ])
    func subscriptionCannotEstablishAuthorization(_ raw: String) throws {
        var state = HanlinAppleMusicAccessState()
        try state.apply(musicAccessResult(.authorizationStatus, raw), for: .authorizationStatus)
        let result = try musicSubscriptionResult()
        #expect(throws: HanlinAppleMusicAccessState.Failure.accessNotGranted) {
            try state.apply(result, for: .subscriptionStatus)
        }
        #expect(state.subscription == nil && state.authorizationStatus == raw)
    }

    @Test(arguments: [
        MusicAuthorization.Status.authorized.rawValue,
        MusicAuthorization.Status.denied.rawValue,
        MusicAuthorization.Status.restricted.rawValue
    ])
    func authorizationRefreshInvalidatesPriorAccountSnapshot(_ raw: String) throws {
        var state = HanlinAppleMusicAccessState()
        try state.apply(musicAccessResult(.authorizationStatus, MusicAuthorization.Status.authorized.rawValue),
            for: .authorizationStatus)
        try state.apply(musicSubscriptionResult(), for: .subscriptionStatus)
        #expect(state.subscription?.canPlayCatalogContent == true)
        #expect(state.subscription?.hasCloudLibraryEnabled == false)
        #expect(state.subscription?.canBecomeSubscriber == false)
        try state.apply(musicAccessResult(.authorizationStatus, raw), for: .authorizationStatus)
        #expect(state.subscription == nil && state.authorizationRequestReceipt == nil)
    }

    @Test(arguments: [
        MusicAuthorization.Status.authorized.rawValue,
        MusicAuthorization.Status.denied.rawValue,
        MusicAuthorization.Status.restricted.rawValue
    ])
    func acknowledgedRequestIsAReceiptRegardlessOfDecision(_ raw: String) throws {
        var state = HanlinAppleMusicAccessState()
        let receipt = musicAccessResult(.requestAuthorization, raw, acknowledged: true)
        try state.apply(receipt, for: .requestAuthorization)
        #expect(state.authorizationRequestReceipt?.authorizationStatus == raw)
        #expect(state.authorizationRequestReceipt?.acknowledged == true)
        state.invalidateCurrentSnapshot()
        #expect(state.authorizationStatus == nil && state.subscription == nil)
        #expect(!state.canReadSubscription && !state.canRequestAuthorization)
        #expect(state.authorizationRequestReceipt?.authorizationStatus == raw)
    }

    @Test(arguments: Array(0..<7))
    func malformedReceiptsCannotChangeCurrentAuthorization(_ scenario: Int) throws {
        var state = HanlinAppleMusicAccessState()
        let original = musicAccessResult(.authorizationStatus, MusicAuthorization.Status.denied.rawValue)
        try state.apply(original, for: .authorizationStatus)
        var bad = musicAccessResult(.authorizationStatus, MusicAuthorization.Status.authorized.rawValue)
        var expected: HanlinMusicOperation = .authorizationStatus
        switch scenario {
        case 0: bad.operation = .requestAuthorization
        case 1: bad.authorizationStatus = nil
        case 2: bad.authorizationStatus = "  "
        case 3: bad.acknowledged = true
        case 4:
            bad.operation = .requestAuthorization; expected = .requestAuthorization
            bad.acknowledged = false
        case 5: bad.subscription = try musicSubscriptionResult().subscription
        default:
            bad.operation = .subscriptionStatus; expected = .subscriptionStatus
        }
        #expect(throws: HanlinAppleMusicAccessState.Failure.self) { try state.apply(bad, for: expected) }
        #expect(state.authorizationStatus == MusicAuthorization.Status.denied.rawValue)
        #expect(state.authorizationRequestReceipt == nil && state.subscription == nil)
    }

    @Test(arguments: HanlinMusicOperation.allCases.filter {
        ![.authorizationStatus, .requestAuthorization, .subscriptionStatus].contains($0)
    })
    func playbackLibraryAndCatalogReceiptsAreNotAccessResults(_ operation: HanlinMusicOperation) throws {
        var state = HanlinAppleMusicAccessState()
        let result = HanlinMusicResult(operation: operation)
        #expect(throws: HanlinAppleMusicAccessState.Failure.unexpectedOperation) {
            try state.apply(result, for: operation)
        }
        #expect(state.authorizationStatus == nil && state.subscription == nil)
    }

    @Test func originalServiceReadsCurrentAuthorizationWithoutARequest() async throws {
        let result = try await HanlinAppleMusicService().execute(.init(operation: .authorizationStatus))
        #expect(result.operation == .authorizationStatus && !result.acknowledged)
        #expect(result.authorizationStatus == MusicAuthorization.currentStatus.rawValue)
        #expect(result.subscription == nil && result.pages.isEmpty && result.playback == nil)
        var state = HanlinAppleMusicAccessState()
        try state.apply(result, for: .authorizationStatus)
        #expect(state.authorizationRequestReceipt == nil)
    }

    @Test func malformedSubscriptionDoesNotReplaceNativeFlags() throws {
        var state = HanlinAppleMusicAccessState()
        try state.apply(musicAccessResult(.authorizationStatus, MusicAuthorization.Status.authorized.rawValue),
            for: .authorizationStatus)
        let valid = try musicSubscriptionResult()
        try state.apply(valid, for: .subscriptionStatus)
        var malformed = valid
        malformed.acknowledged = true
        #expect(throws: HanlinAppleMusicAccessState.Failure.unexpectedPayload) {
            try state.apply(malformed, for: .subscriptionStatus)
        }
        malformed = valid; malformed.subscription = nil
        #expect(throws: HanlinAppleMusicAccessState.Failure.missingSubscription) {
            try state.apply(malformed, for: .subscriptionStatus)
        }
        #expect(state.subscription?.canPlayCatalogContent == true)
        #expect(state.subscription?.hasCloudLibraryEnabled == false)
    }
}

@MainActor
private func musicAccessResult(_ operation: HanlinMusicOperation, _ status: String,
                               acknowledged: Bool = false) -> HanlinMusicResult {
    var result = HanlinMusicResult(operation: operation)
    result.authorizationStatus = status; result.acknowledged = acknowledged
    return result
}

@MainActor
private func musicSubscriptionResult() throws -> HanlinMusicResult {
    var result = HanlinMusicResult(operation: .subscriptionStatus)
    result.subscription = try JSONDecoder().decode(HanlinAppleMusicSubscription.self, from: Data(
        #"{"canPlayCatalogContent":true,"canBecomeSubscriber":false,"hasCloudLibraryEnabled":false}"#.utf8))
    return result
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AI_Hanlin)
/// Original App/session fixtures. They require the actual AI_Hanlin test target.
/// An injected receipt exercises lifetime rules, not a system prompt or account.
@MainActor
@Suite("Apple Music original native application lifecycle")
struct HanlinAppleMusicNativeAppTests {
    private func session() -> NativeAppSession {
        .init(appID: HanlinAppleMusicRoute.appID, presentationStyle: .fullScreen)
    }

    private func controller(_ session: NativeAppSession,
                            operation: @escaping HanlinAppleMusicController.Operation) throws -> HanlinAppleMusicController {
        let controller = try HanlinAppleMusicController(context: .init(session: session), operation: operation)
        controller.presentationChanged(visible: true, foreground: true, active: true)
        return controller
    }

    @Test func routeOnlyPresentsAndRejectsCallerAuthority() throws {
        let valid = HanlinAppleMusicRoute.route()
        try HanlinAppleMusicRoute.validate(valid)
        try HanlinAppleMusicRoute.validate(nil)
        #expect(valid.appID == "hanlin.apple.music" && valid.screen == "authorization")
        #expect(valid.payload.values.isEmpty)
        for payload in [
            ["operation": "request_authorization"], ["canPresentUI": "true"],
            ["owner": "other"], ["sessionID": UUID().uuidString], ["request": "{}"]
        ] {
            #expect(throws: HanlinAppleMusicRoute.Failure.self) {
                try HanlinAppleMusicRoute.validate(.init(appID: valid.appID, screen: valid.screen,
                    payload: .dictionary(payload)))
            }
        }
        #expect(throws: HanlinAppleMusicRoute.Failure.self) {
            try HanlinAppleMusicRoute.validate(.init(appID: "other", screen: valid.screen))
        }
        #expect(throws: HanlinAppleMusicRoute.Failure.self) {
            try HanlinAppleMusicRoute.validate(.init(appID: valid.appID, screen: "play"))
        }
    }

    @Test func openingAndRefreshingNeverRequestAccess() async throws {
        var calls: [HanlinMusicOperation] = []
        let value = try controller(session()) { request in
            calls.append(request.operation)
            return musicAccessResult(request.operation, MusicAuthorization.Status.notDetermined.rawValue)
        }
        value.open(); await value.waitForCurrentOperation()
        value.open(); await value.waitForCurrentOperation()
        #expect(calls == [.authorizationStatus] && value.canRequestAccess)
        value.refresh(); await value.waitForCurrentOperation()
        #expect(calls == [.authorizationStatus, .authorizationStatus])
    }

    @Test func explicitButtonUsesOneOriginalRequestAndThenReadsSubscription() async throws {
        var calls: [HanlinMusicOperation] = []
        let value = try controller(session()) { request in
            calls.append(request.operation)
            switch request.operation {
            case .authorizationStatus:
                return musicAccessResult(request.operation, MusicAuthorization.Status.notDetermined.rawValue)
            case .requestAuthorization:
                return musicAccessResult(request.operation, MusicAuthorization.Status.authorized.rawValue, acknowledged: true)
            case .subscriptionStatus: return try musicSubscriptionResult()
            default: throw HanlinAppleMusicRoute.Failure.invalidResponse
            }
        }
        value.open(); await value.waitForCurrentOperation()
        value.requestAccess(); value.requestAccess()
        await value.waitForCurrentOperation()
        #expect(calls == [.authorizationStatus, .requestAuthorization, .subscriptionStatus])
        #expect(value.access.subscription?.canPlayCatalogContent == true)
        #expect(value.access.authorizationRequestReceipt?.acknowledged == true)
        value.requestAccess(); await value.waitForCurrentOperation()
        #expect(calls.count == 3)
    }

    @Test func deniedAndRestrictedAccessUsesSettingsWithoutImplicitRequest() async throws {
        for status in [MusicAuthorization.Status.denied.rawValue, MusicAuthorization.Status.restricted.rawValue] {
            var calls: [HanlinMusicOperation] = []
            let value = try controller(session()) { request in
                calls.append(request.operation)
                return musicAccessResult(request.operation, status)
            }
            value.open(); await value.waitForCurrentOperation()
            value.requestAccess(); await value.waitForCurrentOperation()
            #expect(calls == [.authorizationStatus] && value.canReviewSettings)
            #expect(value.access.subscription == nil)
        }
    }

    @Test func inactiveNativePromptDoesNotCancelOrReplay() async throws {
        let gate = MusicNativeAppSuspendedAuthorization()
        let value = try controller(session(), operation: gate.invoke)
        value.open(); await value.waitForCurrentOperation()
        value.requestAccess(); await gate.waitUntilStarted()
        value.presentationChanged(visible: true, foreground: true, active: false)
        gate.finish(status: MusicAuthorization.Status.authorized.rawValue)
        await value.waitForCurrentOperation()
        #expect(value.access.authorizationRequestReceipt?.acknowledged == true)
        #expect(value.access.subscription?.canPlayCatalogContent == true)
        value.presentationChanged(visible: true, foreground: true, active: true)
        await value.waitForCurrentOperation()
        #expect(gate.calls == [.authorizationStatus, .requestAuthorization, .subscriptionStatus])
    }

    @Test func backgroundedPromptPreservesReceiptAndRefreshesWithoutReplay() async throws {
        let gate = MusicNativeAppSuspendedAuthorization()
        let value = try controller(session(), operation: gate.invoke)
        value.open(); await value.waitForCurrentOperation()
        value.requestAccess(); await gate.waitUntilStarted()
        value.presentationChanged(visible: true, foreground: false, active: false)
        gate.finish(status: MusicAuthorization.Status.denied.rawValue)
        await value.waitForCurrentOperation()
        #expect(value.access.authorizationRequestReceipt?.acknowledged == true)
        #expect(value.access.authorizationStatus == nil && value.access.subscription == nil)
        value.presentationChanged(visible: true, foreground: true, active: true)
        await value.waitForCurrentOperation()
        #expect(gate.calls == [.authorizationStatus, .requestAuthorization, .authorizationStatus])
        #expect(value.canReviewSettings && !value.canRequestAccess)
    }

    @Test func closedOriginalOwnerCannotStartOrPopulateAnotherSession() async throws {
        let oldSession = session(), newSession = session()
        let gate = MusicNativeAppSuspendedAuthorization()
        let old = try controller(oldSession, operation: gate.invoke)
        let current = try controller(newSession) { request in
            musicAccessResult(request.operation, MusicAuthorization.Status.notDetermined.rawValue)
        }
        old.open(); await old.waitForCurrentOperation()
        old.requestAccess(); await gate.waitUntilStarted()
        oldSession.close()
        gate.finish(status: MusicAuthorization.Status.authorized.rawValue)
        await old.waitForCurrentOperation()
        #expect(old.access.authorizationRequestReceipt?.acknowledged == true)
        #expect(old.access.authorizationStatus == nil && old.access.subscription == nil)
        #expect(current.access.authorizationStatus == nil && current.access.authorizationRequestReceipt == nil)
        #expect(throws: HanlinAppleMusicRoute.Failure.self) {
            try HanlinAppleMusicController(context: .init(session: oldSession))
        }
        #expect(throws: HanlinAppleMusicRoute.Failure.self) {
            try HanlinAppleMusicController(context: .init())
        }
    }

    @Test func invalidResultCannotClaimSuccessfulAuthorization() async throws {
        let value = try controller(session()) { _ in
            HanlinMusicResult(operation: .play)
        }
        value.open(); await value.waitForCurrentOperation()
        #expect(value.errorMessage != nil)
        #expect(value.access.authorizationStatus == nil && value.access.authorizationRequestReceipt == nil)
        #expect(!value.canRequestAccess)
    }

    @Test func subscriptionReadFailureWithholdsSnapshotWithoutRepeatingPermission() async throws {
        var calls: [HanlinMusicOperation] = []
        let value = try controller(session()) { request in
            calls.append(request.operation)
            switch request.operation {
            case .authorizationStatus:
                return musicAccessResult(request.operation, MusicAuthorization.Status.notDetermined.rawValue)
            case .requestAuthorization:
                return musicAccessResult(request.operation, MusicAuthorization.Status.authorized.rawValue, acknowledged: true)
            default:
                throw HanlinAppleMusicError.authorizationRequired(MusicAuthorization.Status.denied.rawValue)
            }
        }
        value.open(); await value.waitForCurrentOperation()
        value.requestAccess(); await value.waitForCurrentOperation()
        #expect(calls == [.authorizationStatus, .requestAuthorization, .subscriptionStatus])
        #expect(value.access.authorizationStatus == nil && value.access.subscription == nil)
        #expect(value.access.authorizationRequestReceipt?.acknowledged == true)
        #expect(value.errorMessage != nil && !value.canRequestAccess)
    }

    @Test func screenCaptureProjectionDoesNotInventPersistentPermission() throws {
        let declaration = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "screen_capture"),
            reason: try LocalizedValue(["en": "Read a screen selected through the native picker."]))
        let projection = NativeCapabilityProjection(declarations: [declaration])
        #expect(projection.diagnostics.isEmpty && projection.supportedRequests.count == 1)
        let request = try #require(projection.supportedRequests.first)
        #expect(request.capability == .screenCapture)
        #expect(NativeCapabilityRegistry.shared.status(for: request) == .notRequested)
    }

    @Test func canonicalProviderUsesOriginalNativeAccessScreen() throws {
        let module = HanlinAppleMusicNativeAppModule()
        let provider = HanlinAppleMusicMiniAppProvider()
        #expect(module.manifest.id == HanlinAppleMusicRoute.appID)
        #expect(module.manifest.requiredCapabilities == ["music"])
        #expect(!module.manifest.areAssistantToolsEnabledByDefault)
        #expect(provider.appID.rawValue == module.manifest.id)
        #expect(provider.descriptor.capabilities.map(\.id.rawValue) == ["music"])
        #expect(provider.descriptor.capabilities.first?.requiresSystemAuthorization == true)
        let projection = module.capabilityProjection(context: NativeAppContext())
        #expect(projection.diagnostics.isEmpty && projection.supportedRequests.count == 1)
        #expect(projection.supportedRequests.first?.capability == .music)
        let request = try #require(projection.supportedRequests.first)
        let expected: NativeCapabilityStatus
        switch MusicAuthorization.currentStatus {
        case .authorized: expected = .allowed
        case .denied, .restricted: expected = .denied
        case .notDetermined: expected = .notRequested
        @unknown default: expected = .unavailable
        }
        #expect(NativeCapabilityRegistry.shared.status(for: request) == expected)
    }
}

@MainActor
private final class MusicNativeAppSuspendedAuthorization {
    private var continuation: CheckedContinuation<HanlinMusicResult, Never>?
    private var started: CheckedContinuation<Void, Never>?
    private var status = MusicAuthorization.Status.notDetermined.rawValue
    private(set) var calls: [HanlinMusicOperation] = []

    func invoke(_ request: HanlinMusicRequest) async throws -> HanlinMusicResult {
        calls.append(request.operation)
        switch request.operation {
        case .authorizationStatus: return musicAccessResult(.authorizationStatus, status)
        case .subscriptionStatus: return try musicSubscriptionResult()
        case .requestAuthorization:
            return await withCheckedContinuation { continuation in
                self.continuation = continuation
                started?.resume(); started = nil
            }
        default: throw HanlinAppleMusicRoute.Failure.invalidResponse
        }
    }

    func waitUntilStarted() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func finish(status: String) {
        self.status = status
        continuation?.resume(returning: musicAccessResult(.requestAuthorization, status, acknowledged: true))
        continuation = nil
    }
}
#endif
#endif
