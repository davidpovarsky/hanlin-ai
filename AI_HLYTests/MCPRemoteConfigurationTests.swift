import Foundation
import HanlinExternalBridge
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Remote MCP configuration and original registry", .serialized)
struct MCPRemoteConfigurationTests {
    @Test func legacyInitializerAndMinimalDecodeKeepInstalledIdentity() throws {
        // Keep the exact original initializer reference callable, including labels.
        let initialize = MCPServerDescriptor.init(
            id:slug:displayName:packageName:requestedVersion:resolvedVersion:entryPoint:
            entryPointRelativePath:binName:entryPointOptions:arguments:environment:
            packageRoot:integrity:installedAt:updatedAt:isGloballyEnabled:
            isEnabledForNewChats:autoStart:compatibility:installedSize:cachedToolCount:
        )
        let id = UUID()
        let server = initialize(id, "fixture", "Fixture", "fixture", nil, "1.0.0",
            "/fixture/index.js", nil, nil, nil, [], [], "/fixture", nil,
            .distantPast, .distantPast, true, true, false, .pendingProbe, 0, 0)
        #expect(server.transportKind == .embeddedNode)
        #expect(server.remoteConfiguration == nil)
        let bytes = try JSONSerialization.data(withJSONObject: [
            "id": id.uuidString, "packageName": "fixture", "resolvedVersion": "1.0.0",
            "entryPoint": "/fixture/index.js"
        ])
        let decoded = try JSONDecoder.mcp.decode(MCPServerDescriptor.self, from: bytes)
        #expect(decoded.id == id)
        #expect(decoded.packageRoot == "/fixture")
        #expect(decoded.isGloballyEnabled && decoded.isEnabledForNewChats)
        #expect(!decoded.autoStart && decoded.remoteConfiguration == nil)
        #expect(decoded.slug == "fixture" && decoded.displayName == "fixture")
    }

    @Test(arguments: ["id", "packageName", "resolvedVersion", "entryPoint"])
    func damagedLegacyIdentityIsStillRejected(_ missing: String) throws {
        var object = [
            "id": UUID().uuidString, "packageName": "fixture",
            "resolvedVersion": "1.0.0", "entryPoint": "/fixture/index.js"
        ]
        object.removeValue(forKey: missing)
        let bytes = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: DecodingError.self) {
            try JSONDecoder.mcp.decode(MCPServerDescriptor.self, from: bytes)
        }
    }

    @Test(arguments: [
        "http://mcp.example.invalid|https://mcp.example.invalid/mcp",
        "https://mcp.example.invalid|http://mcp.example.invalid/mcp",
        "https://mcp.example.invalid|/mcp",
        "https://user@mcp.example.invalid|https://mcp.example.invalid/mcp",
        "https://mcp.example.invalid|https://user:password@mcp.example.invalid/mcp",
        "https://mcp.example.invalid|https://mcp.example.invalid/mcp?token=fixture",
        "https://mcp.example.invalid|https://mcp.example.invalid/mcp#fragment",
        "https://mcp.example.invalid/path|https://mcp.example.invalid/mcp",
        "https://mcp.example.invalid|https://other.example.invalid/mcp",
        "https://mcp.example.invalid:443|https://mcp.example.invalid:8443/mcp",
        "https://mcp.example.invalid?x=1|https://mcp.example.invalid/mcp",
        "https://mcp.example.invalid|file:///mcp"
    ])
    func remoteURLsRejectAmbiguousOrUntrustedRouting(_ input: String) throws {
        let pair = input.split(separator: "|", omittingEmptySubsequences: false)
        let origin = try #require(URL(string: String(pair[0])))
        let resource = try #require(URL(string: String(pair[1])))
        #expect(throws: MCPRemoteServerError.self) {
            try MCPRemoteServerConfiguration(origin: origin, resource: resource)
        }
    }

    @Test func typedResourceSurvivesCodingWithoutInstalledCodeOrCredentials() throws {
        var server = try remoteServer()
        server.installedAt = Date(timeIntervalSince1970: 1_700_000_000)
        server.updatedAt = server.installedAt
        let bytes = try JSONEncoder.mcp.encode(server)
        let object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        #expect(object["transportKind"] as? String == "remoteHTTPS")
        for key in ["packageName", "resolvedVersion", "entryPoint", "packageRoot",
                    "arguments", "environment", "integrity", "compatibility", "installedSize"] {
            #expect(object[key] == nil)
        }
        #expect(try JSONDecoder.mcp.decode(MCPServerDescriptor.self, from: bytes) == server)
        #expect(server.packageName.isEmpty && server.entryPoint.isEmpty && server.packageRoot.isEmpty)
        #expect(!server.isEnabledForNewChats && !server.autoStart)
        let resource = try #require(URL(string: "https://MCP.example.invalid:443/mcp/%2Fscope"))
        let exact = try MCPRemoteServerConfiguration(
            origin: #require(URL(string: "https://mcp.example.invalid")), resource: resource)
        #expect(exact.endpoint.absoluteString == resource.absoluteString)
    }

    @Test(arguments: ["packageName", "environment", "missingTransport", "missingConfiguration", "foreignSlug"])
    func remoteWireCannotMasqueradeAsInstalledCode(_ damage: String) throws {
        let bytes = try JSONEncoder.mcp.encode(remoteServer())
        var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        switch damage {
        case "missingTransport": object.removeValue(forKey: "transportKind")
        case "missingConfiguration": object.removeValue(forKey: "remoteConfiguration")
        case "foreignSlug": object["slug"] = "another-server"
        case "environment": object["environment"] = [["name": "TOKEN", "value": "synthetic"]]
        default: object[damage] = "fake-npm-name"
        }
        let damaged = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: DecodingError.self) {
            try JSONDecoder.mcp.decode(MCPServerDescriptor.self, from: damaged)
        }
    }

    @Test func directConfigDecodeAndBindingCannotBypassResourceValidation() throws {
        let bytes = Data(#"{"origin":"https://mcp.example.invalid","resource":"https://other.example.invalid/mcp"}"#.utf8)
        #expect(throws: MCPRemoteServerError.self) {
            try JSONDecoder.mcp.decode(MCPRemoteServerConfiguration.self, from: bytes)
        }
        let configuration = try remoteConfiguration()
        let credentials = MCPRemoteCredentialProbe()
        let wrong = try MCPRemoteAuthorizationBinding(
            verifiedIdentity: .init(
                issuer: #require(URL(string: "https://issuer.example.invalid")),
                subject: "synthetic-account", resource: #require(URL(string: "https://mcp.example.invalid/mcp/"))
            ),
            credentials: credentials, authorize: { _ in }
        )
        #expect(throws: MCPRemoteServerError.self) { try wrong.validate(for: configuration) }
        #expect(throws: MCPRemoteServerError.self) {
            try MCPRemoteAuthorizationBinding(
                verifiedIdentity: .init(
                    issuer: #require(URL(string: "https://issuer.example.invalid")),
                    subject: "", resource: configuration.resource
                ), credentials: credentials, authorize: { _ in }
            )
        }
    }

    @Test func remoteCannotEnterNodeConfigurationOrInstalledSettings() throws {
        var server = try remoteServer()
        #expect(throws: MCPRemoteServerError.self) {
            try MCPServerConfiguration.make(
                descriptor: server,
                resolvedPaths: .init(
                    packageRoot: URL(fileURLWithPath: "/fixture"),
                    entryPoint: URL(fileURLWithPath: "/fixture/index.js"),
                    entryPointRelativePath: "index.js", requiredMigration: false
                )
            )
        }
        let settings = MCPServerSettings(server: server)
        #expect(throws: MCPRemoteServerError.self) { try settings.apply(to: &server) }
    }

    @Test(arguments: [false, true])
    func originalArrayAndSchemaOneMigrateWithBothVerifiedCopies(_ envelope: Bool) async throws {
        let fixture = try registryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let original = legacyServer()
        let bytes: Data
        if envelope {
            bytes = try JSONEncoder.mcp.encode(MCPServerRegistryDocument(
                schemaVersion: 1, generation: 17, servers: [original]))
        } else {
            bytes = try JSONEncoder.mcp.encode([original])
        }
        try bytes.write(to: fixture.layout.serverRegistry)
        let loaded = try await fixture.store.load()
        #expect(loaded == [original])
        let remote = try remoteServer()
        let committed = try await fixture.store.upsert(remote)
        #expect(Set(committed.map(\.id)) == Set([original.id, remote.id]))
        #expect(committed.first(where: { $0.id == original.id }) == original)
        let primary = try Data(contentsOf: fixture.layout.serverRegistry)
        let backup = try Data(contentsOf: fixture.layout.serverRegistryBackup)
        #expect(primary == backup)
        let document = try JSONDecoder.mcp.decode(MCPServerRegistryDocument.self, from: primary)
        #expect(document.schemaVersion == 2)
        #expect(document.generation == (envelope ? 18 : 1))
        do {
            _ = try await fixture.store.removeRemote(id: original.id)
            Issue.record("A stale remote deletion must not remove an installed package.")
        } catch MCPRemoteServerError.remoteServerRequired {}
        #expect(try Data(contentsOf: fixture.layout.serverRegistry) == primary)
    }

    @Test(arguments: [false, true])
    func unknownSchemaInEitherCopyBlocksRepairAndAllWrites(_ futurePrimary: Bool) async throws {
        let fixture = try registryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let known = try JSONEncoder.mcp.encode(MCPServerRegistryDocument(
            schemaVersion: 1, generation: 17, servers: [legacyServer()]))
        // Header is readable while the future row deliberately is not a current descriptor.
        let future = Data(#"{"schemaVersion":999,"generation":18,"servers":[{"transportKind":"future"}]}"#.utf8)
        let originalPrimary = futurePrimary ? future : known
        let originalBackup = futurePrimary ? known : future
        try originalPrimary.write(to: fixture.layout.serverRegistry)
        try originalBackup.write(to: fixture.layout.serverRegistryBackup)
        for operation in 0..<3 {
            do {
                if operation == 0 { _ = try await fixture.store.load() }
                else if operation == 1 { _ = try await fixture.store.save([]) }
                else { _ = try await fixture.store.retainedSecretReferences() }
                Issue.record("An unknown schema must not be repaired, overwritten, or discarded.")
            } catch MCPServerRegistryError.unsupportedSchema(let version) {
                #expect(version == 999)
            } catch { throw error }
        }
        #expect(try Data(contentsOf: fixture.layout.serverRegistry) == originalPrimary)
        #expect(try Data(contentsOf: fixture.layout.serverRegistryBackup) == originalBackup)
    }

    @Test func interruptedMigrationRecoversTheNewVerifiedBackup() async throws {
        let fixture = try registryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let original = legacyServer()
        let old = try JSONEncoder.mcp.encode(MCPServerRegistryDocument(
            schemaVersion: 1, generation: 5, servers: [original]))
        try old.write(to: fixture.layout.serverRegistry)
        try old.write(to: fixture.layout.serverRegistryBackup)
        let primaryURL = fixture.layout.serverRegistry
        let interrupted = MCPServerRegistryStore(fileLayout: fixture.layout) { data, url in
            if url == primaryURL { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url, options: .atomic)
        }
        let remote = try remoteServer()
        do {
            _ = try await interrupted.upsert(remote)
            Issue.record("The synthetic primary-write failure must be observed.")
        } catch is CocoaError {}
        #expect(try Data(contentsOf: fixture.layout.serverRegistry) == old)
        let recovered = try await fixture.store.load()
        #expect(Set(recovered.map(\.id)) == Set([original.id, remote.id]))
        #expect(try Data(contentsOf: fixture.layout.serverRegistry)
            == Data(contentsOf: fixture.layout.serverRegistryBackup))
    }

    @Test func staleRemoteEditorCannotRestorePreviousEndpointOrNodeEnvironment() async throws {
        let fixture = try registryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let server = try remoteServer()
        _ = try await fixture.store.upsert(server)
        var earlier = try MCPRemoteServerSettings(server: server)
        earlier.displayName = "Earlier editor"
        var current = try MCPRemoteServerSettings(server: server)
        current.configuration = try remoteConfiguration(path: "/other-resource")
        _ = try await fixture.store.updateRemoteSettings(for: server.id, settings: current)
        let before = try Data(contentsOf: fixture.layout.serverRegistry)
        do {
            _ = try await fixture.store.updateRemoteSettings(for: server.id, settings: earlier)
            Issue.record("A stale resource binding must be rejected.")
        } catch MCPRemoteServerError.configurationChanged {}
        do {
            _ = try await fixture.store.replaceEnvironment(
                for: server.id, matching: [], with: [.init(name: "TOKEN", value: "synthetic", secretReference: nil)])
            Issue.record("Remote credentials must never use the npm environment store.")
        } catch MCPRemoteServerError.installedPackageRequired {}
        #expect(try Data(contentsOf: fixture.layout.serverRegistry) == before)
    }

    @Test func publicRemoteRegistrationUsesOriginalRegistryAndConversationSelectionWithoutNode() async throws {
        let fixture = try await providerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let server = try await fixture.mcp.registerRemoteServer(
            configuration: remoteConfiguration(), displayName: "Synthetic remote")
        let chat = UUID()
        #expect(try await fixture.mcp.selectedServers(for: chat).isEmpty)
        _ = try await fixture.mcp.setServer(server.id, selected: true, for: chat)
        #expect(try await fixture.mcp.selectedServers(for: chat) == [server.id])
        #expect(try await MCPChatSelectionStore(fileLayout: fixture.layout).selection(chatID: chat) == [server.id])
        #expect(try await MCPServerRegistryStore(fileLayout: fixture.layout).load() == fixture.mcp.servers)
        #expect(await fixture.provider.nodeRuntime.snapshot().state == .stopped)
        #expect(!fixture.mcp.isRemoteAccountLinkingAvailable)
        do {
            _ = try await fixture.mcp.replacePackage(server.id, latestCompatible: true)
            Issue.record("A remote endpoint must not invoke the original npm installer.")
        } catch MCPRemoteServerError.installedPackageRequired {}
        try await fixture.mcp.uninstall(server.id)
        #expect(fixture.mcp.servers.isEmpty)
        #expect(try await fixture.mcp.selectedServers(for: chat).isEmpty)
        #expect(await fixture.provider.nodeRuntime.snapshot().state == .stopped)
    }

    @Test func missingTrustResolverNeverOpensBrowserOrStartsNode() async throws {
        let fixture = try await providerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let server = try await fixture.mcp.registerRemoteServer(
            configuration: remoteConfiguration(), displayName: "Synthetic remote")
        try await fixture.mcp.setEnabled(true)
        let probe = MCPRemoteCredentialProbe()
        do {
            try await fixture.mcp.authorizeRemoteServer(server.id, using: { _, _ in
                await probe.browserOpened()
                throw MCPRemoteServerError.requiresLinking
            })
            Issue.record("Missing host trust must fail closed.")
        } catch MCPRemoteServerError.requiresLinking {}
        #expect(await probe.browserCalls == 0)
        #expect(await fixture.provider.nodeRuntime.snapshot().state == .stopped)
    }

    @Test func changedTrustWhileBrowserIsOpenRejectsItsLateCompletion() async throws {
        let fixture = try await providerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let configuration = try remoteConfiguration()
        let server = try await fixture.mcp.registerRemoteServer(
            configuration: configuration, displayName: "Synthetic remote")
        try await fixture.mcp.setEnabled(true)
        let barrier = MCPRemoteAuthorizationBarrier()
        let probe = MCPRemoteCredentialProbe()
        let binding = try makeBinding(configuration: configuration, credentials: probe) { _ in
            await barrier.wait()
        }
        await fixture.mcp.setRemoteCredentialResolver { _, _ in binding }
        let authorization = Task { @MainActor in
            try await fixture.mcp.authorizeRemoteServer(server.id, using: { _, _ in
                throw MCPRemoteServerError.requiresLinking
            })
        }
        await barrier.waitUntilArrived()
        await fixture.mcp.setRemoteCredentialResolver(nil)
        await barrier.release()
        do {
            try await authorization.value
            Issue.record("A late browser callback cannot restore a revoked trust configuration.")
        } catch MCPRemoteServerError.authorizationChanged {}
        #expect(await probe.tokenCalls == 0)
        #expect(await fixture.provider.nodeRuntime.snapshot().state == .stopped)
    }

    @Test func untrustedResolverErrorIsNotPublishedInSettings() async throws {
        let fixture = try await providerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let server = try await fixture.mcp.registerRemoteServer(
            configuration: remoteConfiguration(), displayName: "Synthetic remote")
        try await fixture.mcp.setEnabled(true)
        await fixture.mcp.setRemoteCredentialResolver { _, _ in throw MCPRemoteSyntheticPrivateError() }
        do {
            try await fixture.mcp.authorizeRemoteServer(server.id, using: { _, _ in
                throw MCPRemoteServerError.requiresLinking
            })
            Issue.record("The synthetic resolver must fail.")
        } catch MCPRemoteServerError.operationFailed {}
        #expect(fixture.mcp.lastError == MCPRemoteServerError.operationFailed.localizedDescription)
        #expect(fixture.mcp.lastError?.contains("SYNTHETIC_PRIVATE_RESPONSE") == false)
    }

    private func remoteConfiguration(path: String = "/mcp") throws -> MCPRemoteServerConfiguration {
        try .init(
            origin: #require(URL(string: "https://mcp.example.invalid")),
            resource: #require(URL(string: "https://mcp.example.invalid" + path))
        )
    }

    private func remoteServer() throws -> MCPServerDescriptor {
        try .init(remoteConfiguration: remoteConfiguration(), displayName: "Synthetic remote")
    }

    private func legacyServer() -> MCPServerDescriptor {
        .init(slug: "fixture", displayName: "Fixture", packageName: "fixture",
              resolvedVersion: "1.0.0", entryPoint: "/fixture/index.js",
              packageRoot: "/fixture", installedAt: .distantPast, updatedAt: .distantPast,
              compatibility: .pendingProbe)
    }

    private func makeBinding(
        configuration: MCPRemoteServerConfiguration,
        credentials: any HanlinBridgeCredentialProvider,
        authorize: @escaping @MainActor @Sendable (
            _ session: @escaping HanlinBridgeOAuthAuthorizationSession
        ) async throws -> Void
    ) throws -> MCPRemoteAuthorizationBinding {
        try .init(
            verifiedIdentity: .init(
                issuer: #require(URL(string: "https://issuer.example.invalid")),
                subject: "synthetic-account", resource: configuration.resource),
            credentials: credentials, authorize: authorize
        )
    }

    private func registryFixture() throws -> (
        root: URL, layout: MCPFileLayout, store: MCPServerRegistryStore
    ) {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "hanlin-mcp-remote-" + UUID().uuidString, directoryHint: .isDirectory)
        let layout = MCPFileLayout(root: root, legacyMigrationSource: nil)
        try layout.prepareIfNeeded()
        return (root, layout, MCPServerRegistryStore(fileLayout: layout))
    }

    private func providerFixture() async throws -> (
        root: URL, layout: MCPFileLayout, provider: MCPRuntimeProvider, mcp: HanlinApplicationMCP
    ) {
        let fixture = try registryFixture()
        let runtimeLayout = RuntimeFileLayout(root: fixture.root)
        let environment = RuntimeEnvironmentStore(fileLayout: runtimeLayout)
        let runtime = NodeRuntimeService(fileLayout: runtimeLayout, environment: environment)
        let provider = MCPRuntimeProvider(runtime: runtime, fileLayout: fixture.layout, runtimeEnvironment: environment)
        let mcp = HanlinApplicationMCP(provider: provider, validateConversation: { _ in })
        try await mcp.load()
        return (fixture.root, fixture.layout, provider, mcp)
    }
}

private actor MCPRemoteCredentialProbe: HanlinBridgeCredentialProvider {
    private(set) var tokenCalls = 0
    private(set) var browserCalls = 0
    private(set) var revocations = 0

    func accessToken(for resource: URL) async throws -> String {
        tokenCalls += 1
        throw MCPRemoteServerError.requiresLinking
    }
    func revoke() async throws { revocations += 1 }
    func browserOpened() { browserCalls += 1 }
}

private actor MCPRemoteAuthorizationBarrier {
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

private struct MCPRemoteSyntheticPrivateError: LocalizedError {
    var errorDescription: String? { "SYNTHETIC_PRIVATE_RESPONSE" }
}
