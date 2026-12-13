import Foundation
import HanlinAgentCore
import HanlinExternalBridge
import HanlinExternalBridgeUI
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

/// The actual MAIN window owner around P3's original scene. These deterministic
/// tests stop before network authorization; they do not claim a live device route.
@Suite(.timeLimit(.minutes(1))) @MainActor
struct HanlinApplicationBridgeMountTests {
    @Test func standaloneIsAClientAndExistingEmbeddedHostsKeepTheirRole() {
        #expect(HanlinApplicationConfiguration.hanlin.externalAIRole == .client)
        #expect(HanlinApplicationConfiguration(appIdentifier: "notebook").externalAIRole == .host)
        #expect(HanlinApplicationConfiguration(appIdentifier: "other", externalAIRole: .client)
            .externalAIRole == .client)
    }

    @Test func existingSceneInitializersRemainExactCallables() {
        let original: @MainActor (HanlinApplicationContext) -> HanlinApplicationScene =
            HanlinApplicationScene.init(context:)
        let shared: @MainActor (HanlinApplicationContext, @escaping HanlinSharedHistoryInstallationFactory)
            -> HanlinApplicationScene = HanlinApplicationScene.init(context:sharedConversations:)
        let configured: @MainActor (HanlinApplicationContext, HanlinApplicationBridgeConfiguration)
            -> HanlinApplicationScene = HanlinApplicationScene.init(context:externalBridge:)
        _ = (original, shared, configured)
    }

    @Test func unconfiguredHostShowsUnavailableSetupWithoutInventingScopeOrAuthority() async throws {
        let application = MainBridgeApplicationToken()
        let windowID = UUID()
        let owner = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: nil).value
        let scene = owner.scene
        await scene.observe()
        await scene.setAvailability(.visible)
        #expect(!scene.isConfigured && !scene.hasConnectionSetup)
        #expect(scene.scope.account == nil && scene.scope.workspace == nil && scene.scope.document == nil)
        #expect(scene.snapshot.phase == .disabled && scene.snapshot.allowedTools.isEmpty)
        #expect(scene.snapshot.leaseExpiresAt == nil)
        #expect(scene.settingsActions.connect == nil)
        #expect(scene.settingsActions.requestSelectionAccess == nil)
        #expect(scene.settingsActions.requestWriteAccess == nil)
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: nil).value
        #expect(owner.scene === scene)
        try await owner.retire().value
    }

    @Test func explicitSetupReceivesEachActualWindowOnlyAfterConnect() async throws {
        let application = MainBridgeApplicationToken()
        let first = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let second = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let firstID = UUID(), secondID = UUID()
        var received: [UUID] = []
        let configuration = HanlinApplicationBridgeConfiguration(generation: UUID(),
            deviceDisplayName: "iPad", makeInstallation: {
                received.append($0)
                throw HanlinExternalBridgeError.denied
            })
        for (owner, windowID) in [(first, firstID), (second, secondID)] {
            try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
                configuration: configuration).value
            await owner.scene.observe()
            await owner.scene.setAvailability(.visible)
        }
        #expect(first.scene !== second.scene)
        #expect(received.isEmpty)
        try await rejectConnection(first.scene)
        try await rejectConnection(second.scene)
        #expect(received == [firstID, secondID])
        #expect(!first.scene.isConfigured && !second.scene.isConfigured)
        try await first.retire().value
        try await second.retire().value
    }

    @Test(arguments: [MainBridgeReplacement.application, .window, .generation])
    func replacementJoinsCheckedRetirementBeforePublishingSuccessor(_ change: MainBridgeReplacement) async throws {
        let application = MainBridgeApplicationToken(), nextApplication = MainBridgeApplicationToken()
        let windowID = UUID(), generation = UUID()
        let owner = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let state = MainBridgeInstallationState()
        let gate = MainBridgeGate()
        state.drainGate = gate
        let fixture = try makeMainBridgeInstallation(state)
        let initial = HanlinApplicationBridgeConfiguration(generation: generation, deviceDisplayName: "iPad",
            makeInstallation: { _ in fixture.installation })
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: initial).value
        try await rejectConnection(owner.scene)
        let original = owner.scene
        let before = state.invalidations
        var received: [UUID] = []
        let nextWindow = change == .window ? UUID() : windowID
        let next = HanlinApplicationBridgeConfiguration(
            generation: change == .generation ? UUID() : generation,
            deviceDisplayName: "iPad", makeInstallation: {
                received.append($0)
                throw HanlinExternalBridgeError.denied
            })
        let replacement = owner.mount(
            application: ObjectIdentifier(change == .application ? nextApplication : application),
            receivingWindowID: nextWindow, configuration: next)
        #expect(state.invalidations == before + 1)
        await gate.waitUntilEntered()
        #expect(owner.scene === original)
        #expect(original.settingsActions.connect == nil)
        #expect(received.isEmpty && state.drainCalls == 1)
        await gate.release()
        try await replacement.value
        #expect(owner.scene !== original && owner.scene.hasConnectionSetup)
        #expect(!owner.scene.isConfigured && received.isEmpty)
        let successor = owner.scene
        let obsoleteKey = HanlinApplicationBridgeMountKey(application: ObjectIdentifier(application),
            receivingWindowID: windowID, generation: generation)
        #expect(owner.retire(matching: obsoleteKey) == nil)
        #expect(owner.scene === successor && successor.settingsActions.connect != nil)
        try await rejectConnection(owner.scene)
        #expect(received == [nextWindow])
        #expect(await fixture.credentials.accessCalls == 0)
        try await owner.retire().value
    }

    @Test func disappearanceAndNewerMountRejectTheOldPendingReplacement() async throws {
        let application = MainBridgeApplicationToken(), windowID = UUID()
        let owner = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let state = MainBridgeInstallationState(), gate = MainBridgeGate()
        state.drainGate = gate
        let fixture = try makeMainBridgeInstallation(state)
        let initial = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in fixture.installation })
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: initial).value
        try await rejectConnection(owner.scene)
        let original = owner.scene
        var abandonedCalls = 0, latestCalls = 0
        let abandoned = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in abandonedCalls += 1; throw HanlinExternalBridgeError.denied })
        let pending = owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: abandoned)
        await gate.waitUntilEntered()
        let disappearance = owner.retire()
        let latest = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in latestCalls += 1; throw HanlinExternalBridgeError.denied })
        let successor = owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: latest)
        #expect(owner.scene === original && original.settingsActions.connect == nil)
        await gate.release()
        try await disappearance.value
        try await successor.value
        switch await pending.result {
        case .success: Issue.record("A disappeared mount published its stale scene")
        case .failure(let error): #expect(error is CancellationError)
        }
        #expect(owner.scene !== original)
        try await rejectConnection(owner.scene)
        #expect(abandonedCalls == 0 && latestCalls == 1)
        #expect(state.drainCalls == 1)
        try await owner.retire().value
    }

    @Test func failedNativeDrainCannotBeClearedByAnotherMountOrGeneration() async throws {
        let application = MainBridgeApplicationToken(), windowID = UUID()
        let owner = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let state = MainBridgeInstallationState()
        state.failDrain = true
        let fixture = try makeMainBridgeInstallation(state)
        let initial = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in fixture.installation })
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: initial).value
        try await rejectConnection(owner.scene)
        let original = owner.scene
        var nextCalls = 0
        let next = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in nextCalls += 1; throw HanlinExternalBridgeError.denied })
        await expectFailedMainDrain(owner.mount(application: ObjectIdentifier(application),
            receivingWindowID: windowID, configuration: next))
        await expectFailedMainDrain(owner.mount(application: ObjectIdentifier(application),
            receivingWindowID: windowID, configuration: next))
        let other = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: next.makeInstallation)
        await expectFailedMainDrain(owner.mount(application: ObjectIdentifier(application),
            receivingWindowID: windowID, configuration: other))
        #expect(owner.scene === original)
        #expect(original.lastCleanupError != nil && original.settingsActions.connect == nil)
        #expect(nextCalls == 0 && state.drainCalls == 1)
        #expect(await fixture.credentials.accessCalls == 0)
    }

    @Test func synchronousNativeRevocationCanReplaceThePendingMountReentrantly() async throws {
        let application = MainBridgeApplicationToken(), windowID = UUID()
        let owner = HanlinApplicationBridgeOwner(deviceDisplayName: "iPad")
        let state = MainBridgeInstallationState()
        let fixture = try makeMainBridgeInstallation(state)
        let initial = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in fixture.installation })
        try await owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: initial).value
        try await rejectConnection(owner.scene)
        var abandonedCalls = 0, latestCalls = 0
        let abandoned = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in abandonedCalls += 1; throw HanlinExternalBridgeError.denied })
        let latest = HanlinApplicationBridgeConfiguration(generation: UUID(), deviceDisplayName: "iPad",
            makeInstallation: { _ in latestCalls += 1; throw HanlinExternalBridgeError.denied })
        var reentrant: Task<Void, any Error>?
        state.onInvalidate = {
            state.onInvalidate = nil
            reentrant = owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
                configuration: latest)
        }
        let outer = owner.mount(application: ObjectIdentifier(application), receivingWindowID: windowID,
            configuration: abandoned)
        let actualSuccessor = try #require(reentrant)
        try await actualSuccessor.value
        switch await outer.result {
        case .success: Issue.record("Reentrant revocation restored the obsolete mount")
        case .failure(let error): #expect(error is CancellationError)
        }
        try await rejectConnection(owner.scene)
        #expect(abandonedCalls == 0 && latestCalls == 1)
        #expect(state.drainCalls == 1)
        try await owner.retire().value
    }
}

enum MainBridgeReplacement: Sendable { case application, window, generation }
@MainActor private final class MainBridgeApplicationToken { }

@MainActor private final class MainBridgeInstallationState {
    var invalidations = 0
    var drainCalls = 0
    var failDrain = false
    var drainGate: MainBridgeGate?
    var onInvalidate: (@MainActor () -> Void)?
}

@MainActor private func rejectConnection(_ scene: HanlinBridgeHostScene) async throws {
    await scene.setAvailability(.visible)
    let connect = try #require(scene.settingsActions.connect)
    do { try await connect(); Issue.record("Fixture authorization unexpectedly succeeded") }
    catch { #expect(error as? HanlinExternalBridgeError == .denied) }
}

@MainActor private func expectFailedMainDrain(_ task: Task<Void, any Error>) async {
    switch await task.result {
    case .success: Issue.record("Failed native drainage admitted another window owner")
    case .failure(let error): #expect(error as? HanlinBridgeHostRetirementError == .nativeDrainFailed)
    }
}

@MainActor private func makeMainBridgeInstallation(_ state: MainBridgeInstallationState) throws -> (
    installation: HanlinBridgeHostInstallation, credentials: MainBridgeNoNetworkCredentials
) {
    let original = MainBridgeUnusedHost()
    let dispatcher = HanlinHostDispatcher(host: original)
    let bridge = HanlinExternalHostBridge(host: original, dispatcher: dispatcher)
    let credentials = MainBridgeNoNetworkCredentials()
    let transport = try HanlinBridgeHTTPTransport(
        gatewayURL: #require(URL(string: "https://main-bridge-boundary.invalid")), credentials: credentials)
    let device = try HanlinBridgeDeviceIdentity(deviceID: UUID().uuidString, deviceName: "iPad", appName: "Hanlin")
    let client = HanlinExternalBridgeClient(bridge: bridge, transport: transport, device: device)
    let installation = HanlinBridgeHostInstallation(client: client,
        sessionProvider: { throw HanlinExternalBridgeError.denied },
        validateHost: { },
        invalidateExternalAuthority: { state.invalidations += 1; state.onInvalidate?() },
        drainExternalAuthority: {
            state.drainCalls += 1
            if let gate = state.drainGate { await gate.pause() }
            if state.failDrain { throw HanlinExternalBridgeError.denied }
        },
        authorizeConnection: { throw HanlinExternalBridgeError.denied })
    return (installation, credentials)
}

/// Boundary fixture only: the real dispatcher/client are used, but no business
/// session is issued and the explicit authorization callback always rejects.
private actor MainBridgeUnusedHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    func context(for session: HanlinHostSession) async throws -> HanlinHostContext { throw HanlinHostError.staleContext }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog { throw HanlinHostError.staleContext }
    func execute(_ invocation: HanlinHostInvocation, progress: @escaping HanlinHostProgressHandler)
        async throws -> HanlinHostExecutionResult { throw HanlinHostError.staleContext }
    func cancel(_ invocation: HanlinToolInvocationID) async { }
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        throw HanlinHostError.staleContext
    }
}

private actor MainBridgeNoNetworkCredentials: HanlinBridgeCredentialProvider {
    private(set) var accessCalls = 0
    func accessToken(for resource: URL) throws -> String {
        accessCalls += 1
        throw HanlinExternalBridgeError.unauthenticated
    }
    func revoke() { }
}

private actor MainBridgeGate {
    private var entered = false
    private var released = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    func pause() async {
        entered = true
        for waiter in entryWaiters { waiter.resume() }
        entryWaiters.removeAll()
        guard !released else { return }
        await withCheckedContinuation { releaseWaiter = $0 }
    }
    func waitUntilEntered() async {
        guard !entered else { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }
    func release() {
        released = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}
