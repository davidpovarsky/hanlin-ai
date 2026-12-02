import Foundation
import HanlinExternalBridge
import Testing
@testable import AI_Hanlin

/// These tests exercise the original controller, registry and NodeRuntimeService.
/// The only injected boundary is the authorized host's credential resolver.
/// Credentials always throw before an HTTP request, so no engine or MCP transport
/// is replaced and no live issuer/token/device acceptance is implied.
@MainActor
@Suite("Remote MCP controller authorization races", .serialized)
struct MCPRemoteControllerAuthorizationTests {
    @Test func stopDuringFirstResolverWaitRejectsOldIntentAndAllowsAFreshAttempt() async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let gate = MCPRemoteControllerGate()
        let credentials = MCPRemoteDeniedCredentials()
        let resolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "original-account",
            credentials: credentials, firstResolution: gate
        )
        await fixture.controller.setRemoteCredentialResolver {
            try await resolver.resolve($0, configuration: $1)
        }
        let oldStart = Task { try await fixture.controller.start(fixture.server) }
        await gate.waitUntilArrived()
        await fixture.controller.stop(serverID: fixture.server.id)
        await gate.release()
        do {
            try await oldStart.value
            Issue.record("Stop must invalidate a start still awaiting its first account resolution.")
        } catch MCPRemoteServerError.authorizationChanged {}

        #expect(await credentials.tokenResources.isEmpty)
        let oldStatuses = await fixture.controller.statuses()
        #expect(oldStatuses[fixture.server.id]?.state != .running)
        #expect(oldStatuses[fixture.server.id]?.state != .starting)
        #expect(await fixture.runtime.snapshot().state == .stopped)

        // Explicitly starting again creates a new intent; the old stop is not a
        // permanent ban. The real HTTP transport reaches only this denied token.
        try await expectDeniedCredentialAttempt(fixture.controller, server: fixture.server)
        #expect(await credentials.tokenResources.allSatisfy { $0 == fixture.configuration.resource })
        #expect(await credentials.tokenResources.isEmpty == false)
        #expect(await fixture.runtime.snapshot().state == .stopped)
    }

    @Test func endpointCommitDuringResolverWaitRejectsOldResourceAndPersistsRealCAS() async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let gate = MCPRemoteControllerGate()
        let credentials = MCPRemoteDeniedCredentials()
        let resolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "original-account",
            credentials: credentials, firstResolution: gate
        )
        await fixture.controller.setRemoteCredentialResolver {
            try await resolver.resolve($0, configuration: $1)
        }
        let oldStart = Task { try await fixture.controller.start(fixture.server) }
        await gate.waitUntilArrived()

        var settings = try MCPRemoteServerSettings(server: fixture.server)
        settings.configuration = try MCPRemoteServerConfiguration(
            origin: fixture.configuration.origin,
            resource: #require(URL(string: "https://mcp.example.invalid/changed-resource"))
        )
        let committed = try await fixture.controller.updateRemoteSettings(
            for: fixture.server.id, settings: settings
        )
        let updated = try #require(committed.first(where: { $0.id == fixture.server.id }))
        #expect(updated.remoteConfiguration == settings.configuration)
        #expect(try await fixture.registry.load() == committed)
        await gate.release()
        do {
            try await oldStart.value
            Issue.record("An endpoint edit must reject the old resource's suspended start.")
        } catch MCPRemoteServerError.configurationChanged {
        } catch MCPRemoteServerError.authorizationChanged {}

        #expect(await credentials.tokenResources.isEmpty)
        try await expectDeniedCredentialAttempt(fixture.controller, server: updated)
        let requested = await credentials.tokenResources
        #expect(!requested.isEmpty)
        #expect(requested.allSatisfy { $0 == settings.configuration.resource })
        #expect(!requested.contains(fixture.configuration.resource))
        #expect(await fixture.runtime.snapshot().state == .stopped)
    }

    @Test func resolverReplacementCannotPublishTheSuspendedOldPrincipal() async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let gate = MCPRemoteControllerGate()
        let oldCredentials = MCPRemoteDeniedCredentials()
        let newCredentials = MCPRemoteDeniedCredentials()
        let oldResolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "old-account",
            credentials: oldCredentials, firstResolution: gate
        )
        let newResolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "new-account", credentials: newCredentials
        )
        await fixture.controller.setRemoteCredentialResolver {
            try await oldResolver.resolve($0, configuration: $1)
        }
        let oldStart = Task { try await fixture.controller.start(fixture.server) }
        await gate.waitUntilArrived()
        await fixture.controller.setRemoteCredentialResolver {
            try await newResolver.resolve($0, configuration: $1)
        }

        try await expectDeniedCredentialAttempt(fixture.controller, server: fixture.server)
        let currentStatuses = await fixture.controller.statuses()
        await gate.release()
        do {
            try await oldStart.value
            Issue.record("A late old-account resolver must not replace the newer account's attempt.")
        } catch MCPRemoteServerError.authorizationChanged {}
        #expect(await oldCredentials.tokenResources.isEmpty)
        #expect(await newCredentials.tokenResources.isEmpty == false)
        let afterOldCompletion = await fixture.controller.statuses()
        #expect(afterOldCompletion[fixture.server.id]?.state == currentStatuses[fixture.server.id]?.state)
        #expect(afterOldCompletion[fixture.server.id]?.message == currentStatuses[fixture.server.id]?.message)

        let oldIdentity = HanlinBridgeOAuthVerifiedIdentity(
            issuer: try #require(URL(string: "https://issuer.example.invalid")),
            subject: "old-account", resource: fixture.configuration.resource
        )
        let tokenCallsBeforeMismatch = await newCredentials.tokenResources.count
        do {
            try await fixture.controller.start(fixture.server, expectedRemoteIdentity: oldIdentity)
            Issue.record("An explicit old-account Connect intent must not become a new-account connection.")
        } catch MCPRemoteServerError.identityMismatch {}
        #expect(await newCredentials.tokenResources.count == tokenCallsBeforeMismatch)
        #expect(await fixture.runtime.snapshot().state == .stopped)
    }

    @Test(arguments: [true, false])
    func revocationFencesStartsAcrossResolverReplacementEvenWhenDisabled(_ enabled: Bool) async throws {
        let fixture = try await fixture(enabled: enabled)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let revokeGate = MCPRemoteControllerGate()
        let oldCredentials = MCPRemoteDeniedCredentials(revocation: revokeGate)
        let newCredentials = MCPRemoteDeniedCredentials()
        let oldResolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "old-account", credentials: oldCredentials
        )
        let newResolver = MCPRemoteControllerResolver(
            serverID: fixture.server.id, subject: "new-account", credentials: newCredentials
        )
        await fixture.controller.setRemoteCredentialResolver {
            try await oldResolver.resolve($0, configuration: $1)
        }
        let binding = try await oldResolver.resolve(
            fixture.server.id, configuration: fixture.configuration
        )
        let revocation = Task {
            try await fixture.controller.revokeRemoteCredentials(for: fixture.server.id, binding: binding)
        }
        await revokeGate.waitUntilArrived()
        let oldResolutions = await oldResolver.resolutions
        do {
            try await fixture.controller.start(fixture.server)
            Issue.record("No start may resolve credentials while this server is being revoked.")
        } catch MCPRemoteServerError.configurationChanged {}
        #expect(await oldResolver.resolutions == oldResolutions)
        #expect(await oldCredentials.tokenResources.isEmpty)

        // A newer global resolver does not remove the in-progress per-server
        // fence or redirect the captured old-account revocation to its credential.
        await fixture.controller.setRemoteCredentialResolver {
            try await newResolver.resolve($0, configuration: $1)
        }
        do {
            try await fixture.controller.start(fixture.server)
            Issue.record("Replacing the account resolver cannot bypass an active revocation.")
        } catch MCPRemoteServerError.configurationChanged {}
        #expect(await newResolver.resolutions == 0)
        #expect(await newCredentials.tokenResources.isEmpty)

        await revokeGate.release()
        try await revocation.value
        #expect(await oldCredentials.revocations == 1)
        #expect(await newCredentials.revocations == 0)
        #expect(await oldCredentials.tokenResources.isEmpty)
        if enabled {
            try await expectDeniedCredentialAttempt(fixture.controller, server: fixture.server)
            #expect(await newCredentials.tokenResources.isEmpty == false)
        } else {
            do {
                try await fixture.controller.start(fixture.server)
                Issue.record("A disabled server remains disabled after its credential was revoked.")
            } catch MCPRemoteServerError.configurationChanged {}
            #expect(await newCredentials.tokenResources.isEmpty)
        }
        #expect(await fixture.runtime.snapshot().state == .stopped)
    }

    private func expectDeniedCredentialAttempt(
        _ controller: MCPRuntimeController, server: MCPServerDescriptor
    ) async throws {
        do {
            try await controller.start(server)
            Issue.record("A credential provider that supplies no token cannot establish a connection.")
        } catch MCPRemoteServerError.requiresLinking {
        } catch MCPRemoteServerError.connectionFailed {}
    }

    private func fixture(enabled: Bool = true) async throws -> (
        root: URL, runtime: NodeRuntimeService, registry: MCPServerRegistryStore,
        controller: MCPRuntimeController, server: MCPServerDescriptor,
        configuration: MCPRemoteServerConfiguration
    ) {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "hanlin-mcp-controller-" + UUID().uuidString, directoryHint: .isDirectory
        )
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        try layout.prepareIfNeeded()
        let registry = MCPServerRegistryStore(fileLayout: layout)
        let configuration = try MCPRemoteServerConfiguration(
            origin: #require(URL(string: "https://mcp.example.invalid")),
            resource: #require(URL(string: "https://mcp.example.invalid/mcp"))
        )
        let server = try MCPServerDescriptor(
            remoteConfiguration: configuration, displayName: "Synthetic controller resource",
            isGloballyEnabled: enabled
        )
        let committed = try await registry.save([server])
        let saved = try #require(committed.first)
        let runtimeLayout = RuntimeFileLayout(root: root)
        let environment = RuntimeEnvironmentStore(fileLayout: runtimeLayout)
        let runtime = NodeRuntimeService(fileLayout: runtimeLayout, environment: environment)
        let controller = MCPRuntimeController(
            runtime: runtime, registry: registry, secrets: MCPSecretStore(),
            runtimeEnvironment: environment, fileLayout: layout
        )
        return (root, runtime, registry, controller, saved, configuration)
    }
}

private actor MCPRemoteControllerResolver {
    let serverID: UUID
    let subject: String
    let credentials: MCPRemoteDeniedCredentials
    let firstResolution: MCPRemoteControllerGate?
    private(set) var resolutions = 0

    init(
        serverID: UUID, subject: String, credentials: MCPRemoteDeniedCredentials,
        firstResolution: MCPRemoteControllerGate? = nil
    ) {
        self.serverID = serverID
        self.subject = subject
        self.credentials = credentials
        self.firstResolution = firstResolution
    }

    func resolve(
        _ requestedID: UUID, configuration: MCPRemoteServerConfiguration
    ) async throws -> MCPRemoteAuthorizationBinding {
        guard requestedID == serverID else { throw MCPRemoteServerError.identityMismatch }
        resolutions += 1
        if resolutions == 1, let firstResolution { await firstResolution.wait() }
        return try MCPRemoteAuthorizationBinding(
            verifiedIdentity: .init(
                issuer: #require(URL(string: "https://issuer.example.invalid")),
                subject: subject, resource: configuration.resource
            ),
            credentials: credentials,
            authorize: { _ in throw MCPRemoteServerError.requiresLinking }
        )
    }
}

private actor MCPRemoteDeniedCredentials: HanlinBridgeCredentialProvider {
    private(set) var tokenResources: [URL] = []
    private(set) var revocations = 0
    let revocation: MCPRemoteControllerGate?

    init(revocation: MCPRemoteControllerGate? = nil) { self.revocation = revocation }

    func accessToken(for resource: URL) async throws -> String {
        tokenResources.append(resource)
        throw MCPRemoteServerError.requiresLinking
    }

    func revoke() async throws {
        revocations += 1
        if let revocation { await revocation.wait() }
    }
}

private actor MCPRemoteControllerGate {
    private var arrived = false
    private var released = false
    private var arrival: CheckedContinuation<Void, Never>?
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        arrived = true
        arrival?.resume()
        arrival = nil
        guard !released else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilArrived() async {
        guard !arrived else { return }
        await withCheckedContinuation { arrival = $0 }
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}
