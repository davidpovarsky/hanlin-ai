import Foundation
import HanlinAgentCore
import HanlinHostContracts
import Testing
@testable import HanlinExternalBridge
@testable import HanlinExternalBridgeUI

/// New native-root ownership boundaries only. Reuses P3's existing original host
/// and synchronization fixture; never presents these as account/device acceptance.
@Suite(.timeLimit(.minutes(1))) @MainActor
struct HanlinBridgeHostSceneTests {
    @Test func absentInstallationHasNoConnectionOrGrantActions() async throws {
        let scene = HanlinBridgeHostScene(appDisplayName: "Notebook", deviceDisplayName: "iPad")
        await scene.observe()
        await scene.setAvailability(.visible)
        await scene.contextChanged()
        #expect(!scene.isConfigured && !scene.hasConnectionSetup)
        #expect(scene.snapshot.phase == .disabled)
        #expect(scene.snapshot.leaseExpiresAt == nil)
        #expect(scene.snapshot.allowedTools.isEmpty)
        #expect(scene.settingsActions.connect == nil)
        #expect(scene.settingsActions.requestSelectionAccess == nil)
        #expect(scene.settingsActions.requestWriteAccess == nil)
        try await scene.retire().value
    }

    @Test func observationAndVisibilityNeverInvokeSetupOrOAuth() async throws {
        let state = HostSceneState()
        let fixture = try makeInstallation(state)
        let scene = HanlinBridgeHostScene(appDisplayName: "Pinkha", deviceDisplayName: "iPad",
            makeInstallation: { state.factoryCalls += 1; return fixture.installation })
        state.scene = scene
        await scene.observe()
        await scene.setAvailability(.visible)
        await scene.contextChanged()
        #expect(state.factoryCalls == 0 && state.authorizeCalls == 0)
        #expect(await fixture.credentials.accessCalls == 0)
        let connect = try #require(scene.settingsActions.connect)
        do { try await connect(); Issue.record("Fixture authorization unexpectedly succeeded") }
        catch { #expect(error as? HanlinExternalBridgeError == .denied) }
        #expect(state.factoryCalls == 1 && state.authorizeCalls == 1)
        #expect(await fixture.provider.calls == 0)
        #expect(await fixture.credentials.accessCalls == 0)
        #expect(scene.snapshot.allowsWrites == false)
        try await scene.retire().value
    }

    @Test func retirementDrainsLateFactoryAndCannotActivateItsSession() async throws {
        let state = HostSceneState()
        let fixture = try makeInstallation(state)
        let gate = BridgeTestBarrier()
        let scene = HanlinBridgeHostScene(appDisplayName: "Otzaria", deviceDisplayName: "iPad",
            makeInstallation: {
                state.factoryCalls += 1
                await gate.pause() // Deliberately ignores cancellation until the native owner returns.
                return fixture.installation
            })
        state.scene = scene
        await scene.setAvailability(.visible)
        let connect = try #require(scene.settingsActions.connect)
        let pending = Task { try await connect() }
        await gate.waitUntilEntered()
        let draining = scene.retire()
        #expect(scene.settingsActions.connect == nil)
        #expect(scene.snapshot.phase == .disabled)
        await gate.release()
        try await draining.value
        #expect(state.invalidations == 1 && state.drainCalls == 1)
        switch await pending.result {
        case .success: Issue.record("A retired factory was accepted")
        case .failure: break
        }
        #expect(!scene.isConfigured)
        #expect(state.authorizeCalls == 0)
        #expect(await fixture.provider.calls == 0)
        #expect(await fixture.credentials.accessCalls == 0)
    }

    @Test func failedLateFactoryDrainBlocksEveryRetirementAwait() async throws {
        let state = HostSceneState()
        state.failDrain = true
        let drainGate = BridgeTestBarrier()
        state.drainGate = drainGate
        let fixture = try makeInstallation(state)
        let factoryGate = BridgeTestBarrier()
        let scene = HanlinBridgeHostScene(appDisplayName: "Otzaria", deviceDisplayName: "iPad",
            makeInstallation: {
                await factoryGate.pause()
                return fixture.installation
            })
        await scene.setAvailability(.visible)
        let connect = try #require(scene.settingsActions.connect)
        let pending = Task { try await connect() }
        await factoryGate.waitUntilEntered()
        let retirement = scene.retire()
        var retirementReturned = false
        let waiter = Task {
            let result = await retirement.result
            retirementReturned = true
            return result
        }
        await factoryGate.release()
        await drainGate.waitUntilEntered()
        #expect(!retirementReturned)
        #expect(state.invalidations == 1 && state.drainCalls == 1)
        await drainGate.release()
        switch await waiter.value {
        case .success: Issue.record("Failed native drain admitted a replacement owner")
        case .failure(let error):
            #expect(error as? HanlinBridgeHostRetirementError == .nativeDrainFailed)
        }
        switch await scene.retire().result {
        case .success: Issue.record("Repeated retirement erased the failed drain")
        case .failure(let error):
            #expect(error as? HanlinBridgeHostRetirementError == .nativeDrainFailed)
        }
        _ = await pending.result
        #expect(state.drainCalls == 1)
        #expect(scene.lastCleanupError != nil && scene.settingsActions.connect == nil)
        #expect(await fixture.provider.calls == 0)
    }

    @Test func reentrantNativeValidatorCannotPublishInstallation() async throws {
        let state = HostSceneState()
        state.retireFromValidation = true
        let fixture = try makeInstallation(state)
        let scene = HanlinBridgeHostScene(appDisplayName: "Pinkha", deviceDisplayName: "iPad",
            makeInstallation: { fixture.installation })
        state.scene = scene
        await scene.setAvailability(.visible)
        let connect = try #require(scene.settingsActions.connect)
        do { try await connect(); Issue.record("Reentrant revocation was ignored") }
        catch { }
        try await scene.retire().value
        #expect(!scene.isConfigured)
        #expect(state.invalidations == 1)
        #expect(state.authorizeCalls == 0)
        #expect(await fixture.provider.calls == 0)
    }

    @Test func oneInstallationCannotBeClaimedByAnotherWindow() async throws {
        let state = HostSceneState()
        let fixture = try makeInstallation(state)
        let first = HanlinBridgeHostScene(appDisplayName: "Pinkha", deviceDisplayName: "Window A",
            makeInstallation: { fixture.installation })
        await first.setAvailability(.visible)
        let firstConnect = try #require(first.settingsActions.connect)
        do { try await firstConnect() }
        catch { #expect(error as? HanlinExternalBridgeError == .denied) }
        let priorInvalidations = state.invalidations
        let second = HanlinBridgeHostScene(appDisplayName: "Pinkha", deviceDisplayName: "Window B",
            makeInstallation: { fixture.installation })
        await second.setAvailability(.visible)
        let secondConnect = try #require(second.settingsActions.connect)
        do { try await secondConnect(); Issue.record("Client owner was shared") }
        catch { #expect(error as? HanlinExternalBridgeError == .invalidConfiguration) }
        #expect(first.isConfigured)
        #expect(!second.isConfigured)
        #expect(state.invalidations == priorInvalidations)
        try await second.retire().value
        try await first.retire().value
    }

    @Test func inactivePermissionEnableCannotCallNativeAuthority() async throws {
        let state = HostSceneState()
        let fixture = try makeInstallation(state)
        let scene = HanlinBridgeHostScene(appDisplayName: "Pinkha", deviceDisplayName: "iPad",
            makeInstallation: { fixture.installation })
        await scene.setAvailability(.visible)
        let connect = try #require(scene.settingsActions.connect)
        do { try await connect() }
        catch { #expect(error as? HanlinExternalBridgeError == .denied) }
        #expect(!scene.snapshot.hasLiveLease())
        let selection = try #require(scene.settingsActions.requestSelectionAccess)
        do { try await selection(true); Issue.record("Permission enabled without live connection") }
        catch { #expect(error as? HanlinExternalBridgeError == .expiredLease) }
        #expect(state.selectionRequests.isEmpty)
        // Withdrawal remains available. It cannot manufacture a positive opt-in snapshot.
        try await selection(false)
        #expect(state.selectionRequests == [false])
        #expect(scene.snapshot.allowsSelection == false)
        #expect(scene.snapshot.allowsWrites == false)
        try await scene.retire().value
    }

    @Test func hostNoticesHaveEnglishAndHebrewText() {
        for copy in BridgeHostCopy.allCases {
            let english = copy.text(in: Locale(identifier: "en"))
            let hebrew = copy.text(in: Locale(identifier: "he-IL"))
            #expect(english != copy.rawValue && !english.isEmpty)
            #expect(hebrew != copy.rawValue && !hebrew.isEmpty)
            #expect(english != hebrew)
        }
    }
}

@MainActor private final class HostSceneState {
    weak var scene: HanlinBridgeHostScene?
    var factoryCalls = 0
    var authorizeCalls = 0
    var invalidations = 0
    var drainCalls = 0
    var failDrain = false
    var drainGate: BridgeTestBarrier?
    var retireFromValidation = false
    var selectionRequests: [Bool] = []
}

private actor NoNetworkHostCredentials: HanlinBridgeCredentialProvider {
    private(set) var accessCalls = 0
    func accessToken(for resource: URL) throws -> String {
        accessCalls += 1
        throw HanlinExternalBridgeError.unauthenticated
    }
    func revoke() { }
}

private actor NeverIssuedHostSession {
    private(set) var calls = 0
    func issue() throws -> HanlinExternalActivation {
        calls += 1
        throw HanlinExternalBridgeError.denied
    }
}

@MainActor private func makeInstallation(_ state: HostSceneState) throws -> (
    installation: HanlinBridgeHostInstallation,
    credentials: NoNetworkHostCredentials,
    provider: NeverIssuedHostSession
) {
    let originalHost = BridgeTestHost(context: try BridgeFixture.context())
    let dispatcher = HanlinHostDispatcher(host: originalHost)
    let bridge = HanlinExternalHostBridge(host: originalHost, dispatcher: dispatcher)
    let credentials = NoNetworkHostCredentials()
    let transport = try HanlinBridgeHTTPTransport(
        gatewayURL: #require(URL(string: "https://host-boundary.invalid")), credentials: credentials)
    let client = HanlinExternalBridgeClient(bridge: bridge, transport: transport, device: try BridgeFixture.device())
    let provider = NeverIssuedHostSession()
    let installation = HanlinBridgeHostInstallation(client: client, sessionProvider: { try await provider.issue() },
        validateHost: { if state.retireFromValidation { _ = state.scene?.retire() } },
        invalidateExternalAuthority: { state.invalidations += 1 },
        drainExternalAuthority: {
            state.drainCalls += 1
            if let gate = state.drainGate { await gate.pause() }
            if state.failDrain { throw HanlinExternalBridgeError.denied }
        },
        authorizeConnection: { state.authorizeCalls += 1; throw HanlinExternalBridgeError.denied },
        requestSelectionAccess: { state.selectionRequests.append($0) })
    return (installation, credentials, provider)
}
