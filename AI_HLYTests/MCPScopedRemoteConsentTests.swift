import Foundation
import HanlinExternalBridge
import HanlinHostContracts
import Testing
@testable import AI_Hanlin

/// Actual original controller, registry, pinned MCP client and remote HTTP
/// transport. Only the existing HTTP exchange seam supplies deterministic wire
/// responses; these tests do not claim a live issuer or external-client login.
@MainActor
@Suite("Original MCP scoped consent admission", .serialized, .timeLimit(.minutes(1)))
struct MCPScopedRemoteConsentTests {
    @Test(arguments: ["start", "list_tools", "refresh_tools", "capabilities",
                      "resources", "read_resource", "prompts", "prompt", "restart"])
    func nestedRemoteDiscoveryAndLifecycleWithoutAdmissionCannotStart(_ action: String) async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        await expectFailure {
            try await scoped(nil) {
                switch action {
                case "start": try await fixture.controller.start(fixture.server)
                case "list_tools": _ = try await fixture.controller.toolDescriptors(serverIDs: [fixture.server.id])
                case "refresh_tools": try await fixture.controller.refreshTools(fixture.server)
                case "capabilities": _ = try await fixture.controller.capabilities(serverID: fixture.server.id)
                case "resources": _ = try await fixture.controller.resources(serverID: fixture.server.id, cursor: nil)
                case "read_resource": _ = try await fixture.controller.readResource(serverID: fixture.server.id, uri: "fixture://private")
                case "prompts": _ = try await fixture.controller.prompts(serverID: fixture.server.id, cursor: nil)
                case "prompt": _ = try await fixture.controller.prompt(serverID: fixture.server.id, name: "private", arguments: nil)
                default: try await fixture.controller.restart(fixture.server)
                }
            }
        }
        #expect(await fixture.peer.requestCount == 0)
        #expect(await fixture.credentials.requests == 0)
        #expect(await fixture.runtime.snapshot().state == .stopped)
        #expect(await fixture.controller.statuses()[fixture.server.id]?.state != .running)
    }

    @Test(arguments: [false, true])
    func nestedRemoteCallWithoutAdmissionCannotSend(_ alreadyRunning: Bool) async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        if alreadyRunning { try await fixture.controller.start(fixture.server) }
        let requests = await fixture.peer.requestCount
        await expectFailure {
            try await scoped(nil) {
                _ = try await fixture.controller.call(serverID: fixture.server.id,
                    toolName: "remote_echo", argumentsJSON: #"{"text":"hello"}"#)
            }
        }
        #expect(await fixture.peer.toolCallCount == 0)
        #expect(await fixture.peer.requestCount == requests)
        #expect(await fixture.runtime.snapshot().state == .stopped)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test(arguments: ["stop", "resolver", "endpoint"])
    func changedAdmissionDuringOriginalDispatchWaitCannotSend(_ mutation: String) async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let consent = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        let descriptor = try #require(try await fixture.controller.toolDescriptors(
            serverIDs: [fixture.server.id]).first(where: { $0.originalName == "remote_echo" }))
        let gate = ScopedConsentGate()
        let pending = Task {
            try await scoped(consent) {
                try await fixture.controller.call(serverID: fixture.server.id,
                    toolName: descriptor.originalName, argumentsJSON: #"{"text":"hello"}"#,
                    expectedDescriptor: descriptor, beforeDispatch: { await gate.pause() })
            }
        }
        await gate.waitUntilEntered()
        switch mutation {
        case "stop":
            await fixture.controller.stop(serverID: fixture.server.id)
        case "resolver":
            await installResolver(fixture.controller, credentials: fixture.credentials, subject: "replacement-account")
        default:
            var settings = try MCPRemoteServerSettings(server: fixture.server)
            settings.configuration = try MCPRemoteServerConfiguration(
                origin: fixture.configuration.origin,
                resource: #require(URL(string: "https://mcp.example.invalid/replacement")))
            let committed = try await fixture.controller.updateRemoteSettings(for: fixture.server.id, settings: settings)
            #expect(try await fixture.registry.load() == committed)
            #expect(committed.first(where: { $0.id == fixture.server.id })?.remoteConfiguration == settings.configuration)
        }
        await gate.release()
        await expectFailure { _ = try await pending.value }
        #expect(await fixture.peer.toolCallCount == 0)
        #expect(await fixture.runtime.snapshot().state == .stopped)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test func revokedOriginalApprovalIsCheckedAfterControllerWaits() async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let consent = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        let suite = "hanlin.scoped-consent." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let grants = HanlinToolApprovalStore(defaults: defaults)
        let grant = try scope(server: fixture.server, consent: consent)
        #expect(grants.remember(grant, title: "Original remote tool"))
        let gate = ScopedConsentGate()
        let pending = Task {
            try await scoped(consent) {
                try await MCPRemoteToolConsentContext.$originalMCPServerID.withValue(fixture.server.id) {
                    try await MCPRemoteToolConsentContext.$validateOriginalDispatch.withValue({ _ in
                        guard grants.allows(grant) else { throw HanlinHostError.denied }
                    }) {
                        try await fixture.controller.call(serverID: fixture.server.id,
                            toolName: "remote_echo", argumentsJSON: #"{"text":"hello"}"#,
                            beforeDispatch: { await gate.pause() })
                    }
                }
            }
        }
        await gate.waitUntilEntered()
        #expect(grants.revokeAll())
        await gate.release()
        await expectFailure { _ = try await pending.value }
        #expect(await fixture.peer.toolCallCount == 0)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test(arguments: [false, true])
    func originalApprovalIsRecheckedAfterToolCredentialsReturn(_ revoke: Bool) async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let consent = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        let suite = "hanlin.credential-consent." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let grants = HanlinToolApprovalStore(defaults: defaults)
        let grant = try scope(server: fixture.server, consent: consent)
        #expect(grants.remember(grant, title: "Original remote tool"))
        let arguments = #"{"text":"unchanged business arguments"}"#
        let gate = ScopedConsentGate()
        await fixture.credentials.holdNextRequest(gate)
        let priorRequests = await fixture.peer.requestCount
        var validations = 0
        let pending = Task {
            try await scoped(consent) {
                try await MCPRemoteToolConsentContext.$originalMCPServerID.withValue(fixture.server.id) {
                    try await MCPRemoteToolConsentContext.$validateOriginalDispatch.withValue({ actualArguments in
                        validations += 1
                        #expect(actualArguments == arguments)
                        guard grants.allows(grant) else { throw HanlinHostError.denied }
                    }) {
                        try await fixture.controller.call(serverID: fixture.server.id,
                            toolName: "remote_echo", argumentsJSON: arguments)
                    }
                }
            }
        }
        defer { pending.cancel(); Task { await gate.release() } }
        await gate.waitUntilEntered()
        #expect(validations == 1)
        #expect(await fixture.peer.requestCount == priorRequests)
        if revoke { #expect(grants.revokeAll()) }
        await gate.release()
        if revoke {
            await expectFailure { _ = try await pending.value }
            #expect(await fixture.peer.requestCount == priorRequests)
            #expect(await fixture.peer.toolCallCount == 0)
        } else {
            let output = try await pending.value
            #expect(!output.isError)
            #expect(await fixture.peer.toolCallCount == 1)
        }
        // Proves the official Client.send task carried the original validator
        // through the actual transport's awaited credential provider.
        #expect(validations == 2)
        #expect(await fixture.runtime.snapshot().state == .stopped)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test func revokedBusinessGrantDoesNotSuppressOriginalSubmittedCancellation() async throws {
        let fixture = try await fixture(holdToolResponses: true)
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let consent = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        let suite = "hanlin.cancel-consent." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let grants = HanlinToolApprovalStore(defaults: defaults)
        let grant = try scope(server: fixture.server, consent: consent)
        #expect(grants.remember(grant, title: "Original submitted tool"))
        var validations = 0
        let pending = Task {
            try await scoped(consent) {
                try await MCPRemoteToolConsentContext.$originalMCPServerID.withValue(fixture.server.id) {
                    try await MCPRemoteToolConsentContext.$validateOriginalDispatch.withValue({ _ in
                        validations += 1
                        guard grants.allows(grant) else { throw HanlinHostError.denied }
                    }) {
                        try await fixture.controller.call(serverID: fixture.server.id,
                            toolName: "remote_echo", argumentsJSON: #"{"text":"one original effect"}"#)
                    }
                }
            }
        }
        defer { pending.cancel() }
        await fixture.peer.waitForToolCall()
        let originalIDs = await fixture.peer.toolRequestIDs
        #expect(originalIDs.count == 1 && validations == 2)
        #expect(grants.revokeAll())
        pending.cancel()
        await expectFailure { _ = try await pending.value }
        await fixture.peer.waitForCancellation()
        // Cancellation belongs to the already-submitted original request, not
        // a new invocation. Revocation must neither replay nor suppress it.
        #expect(await fixture.peer.cancelledRequestIDs == originalIDs)
        #expect(await fixture.peer.toolCallCount == 1)
        #expect(validations == 2)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test(arguments: ["foo-bar", "foo_bar"])
    func originalCatalogCollisionAliasStillDispatchesExactOriginalTool(_ originalName: String) async throws {
        let fixture = try await fixture(toolNames: ["foo-bar", "foo_bar"])
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let descriptors = try await fixture.controller.toolDescriptors(serverIDs: [fixture.server.id])
        #expect(descriptors.count == 2)
        #expect(Set(descriptors.map(\.exposedName)).count == 2)
        let descriptor = try #require(descriptors.first(where: { $0.originalName == originalName }))
        let rawAlias = MCPToolNameCodec.exposedName(serverSlug: fixture.server.slug,
            toolName: originalName, discriminator: "\(fixture.server.id.uuidString):\(originalName)")
        if originalName == "foo_bar" { #expect(descriptor.exposedName != rawAlias) }
        let output = try await fixture.controller.call(serverID: fixture.server.id,
            toolName: originalName, argumentsJSON: #"{"text":"hello"}"#, expectedDescriptor: descriptor)
        #expect(!output.isError)
        #expect(await fixture.peer.calledNames == [originalName])
        #expect(await fixture.runtime.snapshot().state == .stopped)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test func changedOriginalSchemaCannotPassSessionAliasNormalization() async throws {
        let fixture = try await fixture(toolNames: ["foo-bar", "foo_bar"])
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let session = try await fixture.controller.ensureRunning(fixture.server, reason: .diagnostics)
        let descriptors = try await fixture.controller.toolDescriptors(serverIDs: [fixture.server.id])
        var changed = try #require(descriptors.first(where: { $0.originalName == "foo_bar" }))
        changed.inputSchemaJSON = Data(#"{"type":"object","properties":{"text":{"type":"integer"}}}"#.utf8)
        await expectFailure {
            _ = try await session.call(name: changed.originalName, argumentsJSON: #"{"text":"hello"}"#,
                expectedDescriptor: changed)
        }
        #expect(await fixture.peer.toolCallCount == 0)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test func identicalDescriptorAccountAndSessionRotationRequireFreshConsent() async throws {
        let fixture = try await fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try await fixture.controller.start(fixture.server)
        let old = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        let descriptors = try await fixture.controller.toolDescriptors(serverIDs: [fixture.server.id])
        await installResolver(fixture.controller, credentials: fixture.credentials, subject: "replacement-account")
        try await fixture.controller.start(fixture.server)
        let fresh = try #require(try await fixture.controller.remoteToolConsent(serverID: fixture.server.id))
        #expect(fresh != old)
        #expect(try await fixture.controller.toolDescriptors(serverIDs: [fixture.server.id]) == descriptors)
        await expectFailure {
            try await scoped(old) {
                _ = try await fixture.controller.call(serverID: fixture.server.id,
                    toolName: "remote_echo", argumentsJSON: #"{"text":"hello"}"#)
            }
        }
        #expect(await fixture.peer.toolCallCount == 0)
        let result = try await scoped(fresh) {
            try await fixture.controller.call(serverID: fixture.server.id,
                toolName: "remote_echo", argumentsJSON: #"{"text":"hello"}"#)
        }
        #expect(!result.isError)
        #expect(await fixture.peer.toolCallCount == 1)
        await fixture.controller.stop(serverID: fixture.server.id)
    }

    @Test(arguments: ["resource", "origin", "issuer", "principal", "generation",
                      "authorization_revision", "intent", "controller"])
    func rememberedGrantIsBoundToExactRemoteConfigurationAndAdmission(_ change: String) throws {
        let configuration = try MCPRemoteServerConfiguration(
            origin: #require(URL(string: "https://mcp.example.invalid")),
            resource: #require(URL(string: "https://mcp.example.invalid/mcp")))
        let server = try MCPServerDescriptor(remoteConfiguration: configuration, displayName: "Remote")
        let controllerID = UUID()
        let old = try consent(server: server, controllerID: controllerID)
        var updated = server
        if change == "resource" {
            updated.remoteConfiguration = try MCPRemoteServerConfiguration(origin: configuration.origin,
                resource: #require(URL(string: "https://mcp.example.invalid/replacement")))
        } else if change == "origin" {
            updated.remoteConfiguration = try MCPRemoteServerConfiguration(
                origin: #require(URL(string: "https://other.example.invalid")),
                resource: #require(URL(string: "https://other.example.invalid/mcp")))
        }
        let replacement = try consent(server: updated,
            controllerID: change == "controller" ? UUID() : controllerID,
            generation: change == "generation" ? 2 : 1,
            authorizationRevision: change == "authorization_revision" ? 2 : 1,
            intentRevision: change == "intent" ? 2 : 1,
            issuer: change == "issuer" ? "https://other-issuer.example.invalid" : "https://issuer.example.invalid",
            subject: change == "principal" ? "replacement-account" : "original-account")
        let suite = "hanlin.scoped-consent." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let grants = HanlinToolApprovalStore(defaults: defaults)
        let oldScope = try scope(server: server, consent: old)
        let newScope = try scope(server: updated, consent: replacement)
        #expect(grants.remember(oldScope, title: "Original tool"))
        #expect(grants.allows(oldScope))
        #expect(!grants.allows(newScope))
        #expect(oldScope != newScope)
        #expect(updated.id == server.id)
    }

    @Test(arguments: [false, true])
    func nativeManagementPreservesLocalTargetsAndRejectsScopedRemoteTargets(_ scoped: Bool) throws {
        let configuration = try MCPRemoteServerConfiguration(
            origin: #require(URL(string: "https://mcp.example.invalid")),
            resource: #require(URL(string: "https://mcp.example.invalid/mcp")))
        let remote = try MCPServerDescriptor(remoteConfiguration: configuration, displayName: "Remote")
        let local = MCPServerDescriptor(slug: "local", displayName: "Local", packageName: "fixture",
            resolvedVersion: "1.0.0", entryPoint: "index.js", packageRoot: "/fixture",
            compatibility: .pendingProbe)
        try MCPRemoteToolConsentContext.$requiresBoundRemoteConsent.withValue(scoped) {
            try ManageMCPServersTool.requireScopedManagementTarget(local)
            if scoped {
                do {
                    try ManageMCPServersTool.requireScopedManagementTarget(remote)
                    Issue.record("Scoped native management must reject the remote target.")
                } catch MCPRemoteServerError.authorizationChanged {}
            } else {
                try ManageMCPServersTool.requireScopedManagementTarget(remote)
            }
        }
    }

    @Test func sharedLocalDefinitionCannotEscalateIntoUnboundRemoteDiscovery() async throws {
        let remote = try await fixture()
        defer { try? FileManager.default.removeItem(at: remote.root) }
        let local = try OriginalLocalExecutionFixture.make {
            _ = try await remote.controller.toolDescriptors(serverIDs: [remote.server.id])
            return "This remote catalog must never be returned."
        }
        let result = try await local.executor.execute(local.invocation, progress: { _ in })
        #expect(local.source.calls == 1)
        #expect(local.source.observedScopedRemoteRequirement)
        #expect(local.source.observedRemoteConsent == nil)
        #expect(await remote.peer.requestCount == 0)
        #expect(await remote.credentials.requests == 0)
        #expect(await remote.runtime.snapshot().state == .stopped)
        guard case .failed = result.result.outcome else {
            Issue.record("A rejected nested remote lookup must not return a successful native receipt.")
            return
        }
    }

    private struct Fixture {
        let root: URL
        let configuration: MCPRemoteServerConfiguration
        let server: MCPServerDescriptor
        let registry: MCPServerRegistryStore
        let runtime: NodeRuntimeService
        let controller: MCPRuntimeController
        let peer: ScopedConsentPeer
        let credentials: ScopedConsentCredentials
    }

    private func fixture(toolNames: [String] = ["remote_echo"],
                         holdToolResponses: Bool = false) async throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-original-consent-" + UUID().uuidString, isDirectory: true)
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        try layout.prepareIfNeeded()
        let registry = MCPServerRegistryStore(fileLayout: layout)
        let configuration = try MCPRemoteServerConfiguration(
            origin: #require(URL(string: "https://mcp.example.invalid")),
            resource: #require(URL(string: "https://mcp.example.invalid/mcp")))
        let server = try MCPServerDescriptor(remoteConfiguration: configuration, displayName: "Controlled peer")
        let saved = try #require(try await registry.save([server]).first)
        let runtimeLayout = RuntimeFileLayout(root: root)
        let environment = RuntimeEnvironmentStore(fileLayout: runtimeLayout)
        let runtime = NodeRuntimeService(fileLayout: runtimeLayout, environment: environment)
        let peer = ScopedConsentPeer(toolNames: toolNames, holdToolResponses: holdToolResponses)
        let credentials = ScopedConsentCredentials()
        let controller = MCPRuntimeController(runtime: runtime, registry: registry, secrets: MCPSecretStore(),
            runtimeEnvironment: environment, fileLayout: layout,
            remoteExchangeFactory: { ScopedConsentExchange(peer: peer) })
        await installResolver(controller, credentials: credentials, subject: "original-account")
        return Fixture(root: root, configuration: configuration, server: saved, registry: registry,
            runtime: runtime, controller: controller, peer: peer, credentials: credentials)
    }

    private func installResolver(_ controller: MCPRuntimeController,
                                 credentials: ScopedConsentCredentials, subject: String) async {
        await controller.setRemoteCredentialResolver { _, configuration in
            try MCPRemoteAuthorizationBinding(verifiedIdentity: .init(
                issuer: URL(string: "https://issuer.example.invalid")!,
                subject: subject, resource: configuration.resource),
                credentials: credentials, authorize: { _ in throw MCPRemoteServerError.requiresLinking })
        }
    }

    private func scoped<Result>(_ consent: MCPRemoteToolConsent?,
                                operation: () async throws -> Result) async rethrows -> Result {
        try await MCPRemoteToolConsentContext.$requiresBoundRemoteConsent.withValue(true) {
            try await MCPRemoteToolConsentContext.$expected.withValue(consent, operation: operation)
        }
    }

    private func expectFailure(_ operation: () async throws -> Void) async {
        do {
            try await operation()
            Issue.record("The original operation must reject before dispatch.")
        } catch {}
    }

    private func consent(server: MCPServerDescriptor, controllerID: UUID,
                         generation: UInt64 = 1, authorizationRevision: UInt64 = 1,
                         intentRevision: UInt64 = 1,
                         issuer: String = "https://issuer.example.invalid",
                         subject: String = "original-account") throws -> MCPRemoteToolConsent {
        let configuration = try #require(server.remoteConfiguration)
        return try MCPRemoteToolConsent(controllerID: controllerID, serverID: server.id,
            generation: generation, authorizationRevision: authorizationRevision,
            intentRevision: intentRevision, configuration: configuration,
            verifiedIdentity: .init(issuer: #require(URL(string: issuer)), subject: subject,
                                    resource: configuration.resource))
    }

    private func scope(server: MCPServerDescriptor,
                       consent: MCPRemoteToolConsent) throws -> HanlinToolApprovalScope {
        HanlinToolApprovalScope(app: "fixture", account: "host-account", workspace: "workspace",
            providerID: server.id.uuidString, toolID: "remote_echo",
            manifestFingerprint: try HanlinToolApprovalScopeFactory.mcpProviderFingerprint(
                for: server, consent: consent, requiresBoundConsent: true),
            permissionFingerprint: String(repeating: "a", count: 64))
    }
}

private actor ScopedConsentCredentials: HanlinBridgeCredentialProvider {
    private(set) var requests = 0
    private var nextRequestGate: ScopedConsentGate?
    func holdNextRequest(_ gate: ScopedConsentGate) { nextRequestGate = gate }
    func accessToken(for resource: URL) async throws -> String {
        requests += 1
        let gate = nextRequestGate
        nextRequestGate = nil
        if let gate { await gate.pause() }
        return "non-production-test-token"
    }
    func revoke() async throws {}
}

private actor ScopedConsentGate {
    private var entered = false
    private var released = false
    private var arrivals: [CheckedContinuation<Void, Never>] = []
    private var resume: CheckedContinuation<Void, Never>?
    func pause() async {
        entered = true
        let waiting = arrivals
        arrivals.removeAll()
        for arrival in waiting { arrival.resume() }
        if !released { await withCheckedContinuation { resume = $0 } }
    }
    func waitUntilEntered() async {
        if !entered { await withCheckedContinuation { arrivals.append($0) } }
    }
    func release() {
        released = true
        resume?.resume()
        resume = nil
    }
}

private actor ScopedConsentPeer {
    let toolNames: [String]
    let holdToolResponses: Bool
    private(set) var requestCount = 0
    private(set) var calledNames: [String] = []
    private(set) var toolRequestIDs: [Data] = []
    private(set) var cancelledRequestIDs: [Data] = []
    private var toolCallWaiters: [CheckedContinuation<Void, Never>] = []
    private var cancellationWaiters: [CheckedContinuation<Void, Never>] = []
    var toolCallCount: Int { calledNames.count }
    init(toolNames: [String], holdToolResponses: Bool) {
        self.toolNames = toolNames
        self.holdToolResponses = holdToolResponses
    }
    func waitForToolCall() async {
        if toolRequestIDs.isEmpty { await withCheckedContinuation { toolCallWaiters.append($0) } }
    }
    func waitForCancellation() async {
        if cancelledRequestIDs.isEmpty { await withCheckedContinuation { cancellationWaiters.append($0) } }
    }

    func accept(_ body: Data, request: URLRequest, exchange: ScopedConsentExchange) {
        do {
            requestCount += 1
            let message = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let method = try #require(message["method"] as? String)
            guard let id = message["id"] else {
                if method == "notifications/cancelled" {
                    let parameters = try #require(message["params"] as? [String: Any])
                    let cancelledID = try #require(parameters["requestId"])
                    cancelledRequestIDs.append(try JSONSerialization.data(
                        withJSONObject: ["id": cancelledID], options: [.sortedKeys]))
                    let waiters = cancellationWaiters
                    cancellationWaiters.removeAll()
                    for waiter in waiters { waiter.resume() }
                }
                exchange.reply(Data(), url: try #require(request.url), status: 202)
                return
            }
            let result: [String: Any]
            switch method {
            case "initialize":
                result = ["protocolVersion": "2025-11-25", "capabilities": ["tools": [:]],
                          "serverInfo": ["name": "controlled-original-peer", "version": "1"]]
            case "tools/list":
                result = ["tools": toolNames.map { name in
                    ["name": name, "description": "Deterministic original tool",
                     "inputSchema": ["type": "object",
                         "properties": ["text": ["type": "string"]],
                         "required": ["text"], "additionalProperties": false],
                     "annotations": ["readOnlyHint": false]] as [String: Any]
                }]
            case "tools/call":
                let parameters = try #require(message["params"] as? [String: Any])
                calledNames.append(try #require(parameters["name"] as? String))
                toolRequestIDs.append(try JSONSerialization.data(
                    withJSONObject: ["id": id], options: [.sortedKeys]))
                let waiters = toolCallWaiters
                toolCallWaiters.removeAll()
                for waiter in waiters { waiter.resume() }
                if holdToolResponses { return }
                result = ["content": [["type": "text", "text": "original-receipt"]], "isError": false]
            default:
                throw ScopedConsentWireFailure.unexpectedMethod
            }
            let bytes = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "result": result],
                options: [.sortedKeys])
            exchange.reply(bytes, url: try #require(request.url), status: 200)
        } catch { exchange.fail(error) }
    }
}

private enum ScopedConsentWireFailure: Error { case unexpectedMethod }

private final class ScopedConsentExchange: MCPRemoteHTTPExchanging, Sendable {
    let events: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>
    private let continuation: AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.Continuation
    private let peer: ScopedConsentPeer
    init(peer: ScopedConsentPeer) {
        self.peer = peer
        let pair = AsyncThrowingStream<MCPRemoteHTTPEvent, Error>.makeStream()
        events = pair.stream
        continuation = pair.continuation
    }
    func start(request: URLRequest, body: Data) {
        Task { await peer.accept(body, request: request, exchange: self) }
    }
    func cancel() { continuation.finish(throwing: CancellationError()) }
    func reply(_ data: Data, url: URL, status: Int) {
        continuation.yield(.response(.init(status: status, url: url,
            contentType: status == 200 ? "application/json" : nil,
            sessionID: nil, expectedLength: Int64(data.count))))
        if !data.isEmpty { continuation.yield(.bytes(data)) }
        continuation.finish()
    }
    func fail(_ error: any Error) { continuation.finish(throwing: error) }
}
