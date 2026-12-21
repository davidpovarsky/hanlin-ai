import HanlinPlatformContracts
import Foundation
import HanlinExternalBridge
import MCP

actor MCPRuntimeController {
    private let runtime: NodeRuntimeService
    private let registry: MCPServerRegistryStore
    private let secrets: MCPSecretStore
    private let runtimeEnvironment: RuntimeEnvironmentStore
    private let pathResolver: MCPServerPathResolver
    private let remoteExchangeFactory: @Sendable () -> any MCPRemoteHTTPExchanging
    private let catalog = MCPToolCatalog()
    private let remoteConsentControllerID = UUID()
    private var slots: [UUID: MCPServerRuntimeSlot] = [:]
    private var remoteCredentialResolver: MCPRemoteCredentialResolver?
    private var remoteAuthorizationRevision: UInt64 = 0
    private var remoteAuthorizationIsChanging = false
    private var remoteServerIDs: Set<UUID> = []
    private var remoteAdministration: Set<UUID> = []
    private var remoteIntentRevisions: [UUID: UInt64] = [:]
    private var remoteCatalogRevisions: [UUID: UInt64] = [:]
    private var remoteAuthorizations: [UUID: MCPRemoteSessionAuthorization] = [:]

    init(
        runtime: NodeRuntimeService,
        registry: MCPServerRegistryStore = MCPServerRegistryStore(),
        secrets: MCPSecretStore = MCPSecretStore(),
        runtimeEnvironment: RuntimeEnvironmentStore = AppRuntimeCore.shared.environment,
        fileLayout: MCPFileLayout = .default
    ) {
        self.init(runtime: runtime, registry: registry, secrets: secrets,
            runtimeEnvironment: runtimeEnvironment, fileLayout: fileLayout,
            remoteExchangeFactory: { MCPRemoteHTTPExchange() })
    }

    /// Uses the original remote HTTP transport with its existing exchange seam.
    /// The original initializer and production URLSession behavior stay intact.
    init(runtime: NodeRuntimeService, registry: MCPServerRegistryStore,
         secrets: MCPSecretStore, runtimeEnvironment: RuntimeEnvironmentStore,
         fileLayout: MCPFileLayout,
         remoteExchangeFactory: @escaping @Sendable () -> any MCPRemoteHTTPExchanging) {
        self.runtime = runtime
        self.registry = registry
        self.secrets = secrets
        self.runtimeEnvironment = runtimeEnvironment
        self.remoteExchangeFactory = remoteExchangeFactory
        pathResolver = MCPServerPathResolver(fileLayout: fileLayout)
    }

    /// Replacing the host account resolver immediately fences all old remote
    /// admissions. Retire every captured generation before admitting the latest
    /// resolver; an older setter can never stop a successor's connection.
    func setRemoteCredentialResolver(_ resolver: MCPRemoteCredentialResolver?) async {
        remoteAuthorizationRevision &+= 1
        let revision = remoteAuthorizationRevision
        remoteAuthorizationIsChanging = true
        remoteCredentialResolver = nil
        var retiring: [Task<MCPClientSession?, Error>] = []
        for serverID in remoteServerIDs {
            if let task = beginRemoteRetirement(serverID: serverID) { retiring.append(task) }
        }
        for task in retiring { _ = try? await task.value }
        guard revision == remoteAuthorizationRevision else { return }
        remoteAuthorizations.removeAll()
        remoteCredentialResolver = resolver
        remoteAuthorizationIsChanging = false
    }

    func statuses() -> [UUID: MCPServerStatus] {
        slots.reduce(into: [:]) { result, pair in
            result[pair.key] = MCPServerStatus(
                id: pair.key,
                state: pair.value.phase,
                toolCount: pair.value.toolCount,
                message: pair.value.lastError,
                failure: pair.value.failure,
                generation: pair.value.generation,
                startedAt: pair.value.startedAt,
                stoppedAt: pair.value.stoppedAt,
                presentationIcons: pair.value.phase == .running ? pair.value.presentationIcons : nil
            )
        }
    }

    func migratePersistedPaths(
        in servers: [MCPServerDescriptor]
    ) async -> [MCPServerDescriptor] {
        var migratedServers: [MCPServerDescriptor] = []
        for server in servers {
            // Remote descriptors have no installed package path to migrate.
            if server.remoteConfiguration != nil {
                migratedServers.append(server)
                continue
            }
            do {
                let prepared = try await prepareServerForStart(server)
                migratedServers.append(prepared.descriptor)
            } catch {
                let classified = failure(for: error)
                var slot = slots[server.id] ?? MCPServerRuntimeSlot()
                slot.phase = .failed
                slot.lastError = classified.message
                slot.failure = classified
                slots[server.id] = slot
                migratedServers.append(server)
            }
        }
        return migratedServers
    }

    func ensureRunning(
        _ server: MCPServerDescriptor,
        reason: MCPActivationReason
    ) async throws -> MCPClientSession {
        try await ensureRunning(server, reason: reason, expectedRemoteIdentity: nil)
    }

    private func ensureRunning(
        _ server: MCPServerDescriptor,
        reason: MCPActivationReason,
        expectedRemoteIdentity: HanlinBridgeOAuthVerifiedIdentity?
    ) async throws -> MCPClientSession {
        try requireScopedRemoteToolConsent(for: server)
        let remoteBinding: MCPResolvedRemoteBinding?
        let remoteIntent: UInt64?
        if server.remoteConfiguration != nil {
            remoteServerIDs.insert(server.id)
            let intent = remoteIntentRevisions[server.id, default: 0]
            remoteIntent = intent
            remoteBinding = try await resolveRemoteBinding(
                for: server, expectedIdentity: expectedRemoteIdentity
            )
            try requireRemoteIntent(intent, serverID: server.id)
            try requireScopedRemoteToolConsent(for: server)
        } else {
            guard server.compatibility.verdict != .unsupported else {
                throw MCPError.incompatiblePackage(server.compatibility.findings.map(\.message))
            }
            remoteBinding = nil
            remoteIntent = nil
        }

        while true {
            try Task.checkCancellation()
            try requireScopedRemoteToolConsent(for: server)
            if let remoteBinding {
                try requireRemoteRevision(remoteBinding.revision)
                try requireRemoteAdmission(server.id)
                if let remoteIntent { try requireRemoteIntent(remoteIntent, serverID: server.id) }
            }
            let slot = slots[server.id] ?? MCPServerRuntimeSlot()
            let acquired: MCPClientSession?
            switch slot.phase {
            case .running:
                if let session = slot.session {
                    acquired = session
                } else {
                    markFailed(serverID: server.id, message: "Running server has no client session.")
                    continue
                }
            case .starting, .stopping:
                if let task = slot.lifecycleTask {
                    acquired = try await task.value
                } else {
                    markFailed(serverID: server.id, message: "Lifecycle state has no active operation.")
                    continue
                }
            case .failed:
                if slot.session != nil
                    || slot.transport != nil
                    || slot.toolChangeTask != nil
                    || slot.terminationTask != nil {
                    _ = try? await beginStop(serverID: server.id).value
                    continue
                }
                acquired = try await beginStart(
                    server, reason: reason,
                    expectedRemoteIdentity: remoteBinding?.binding.verifiedIdentity,
                    remoteIntentRevision: remoteIntent
                ).value
            case .stopped:
                acquired = try await beginStart(
                    server, reason: reason,
                    expectedRemoteIdentity: remoteBinding?.binding.verifiedIdentity,
                    remoteIntentRevision: remoteIntent
                ).value
            }
            try requireScopedRemoteToolConsent(for: server)
            guard let session = acquired else { continue }
            if let remoteBinding {
                try requireAcquiredRemoteSession(session, server: server, binding: remoteBinding)
            }
            return session
        }
    }

    func start(_ server: MCPServerDescriptor) async throws {
        _ = try await ensureRunning(server, reason: .diagnostics)
    }

    /// The explicit Connect flow must not start a different account after its
    /// browser callback or while waiting for an existing lifecycle operation.
    func start(
        _ server: MCPServerDescriptor,
        expectedRemoteIdentity: HanlinBridgeOAuthVerifiedIdentity
    ) async throws {
        guard server.remoteConfiguration != nil else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        _ = try await ensureRunning(
            server, reason: .diagnostics, expectedRemoteIdentity: expectedRemoteIdentity
        )
    }

    func stop(serverID: UUID) async {
        _ = advanceRemoteIntent(serverID)
        if remoteServerIDs.contains(serverID) {
            if let task = beginRemoteRetirement(serverID: serverID) { _ = try? await task.value }
            return
        }
        while true {
            var slot = slots[serverID] ?? MCPServerRuntimeSlot()
            switch slot.phase {
            case .stopped:
                return
            case .starting:
                slot.stopRequested = true
                slots[serverID] = slot
                if let task = slot.lifecycleTask { _ = try? await task.value }
            case .stopping:
                if let task = slot.lifecycleTask { _ = try? await task.value }
                else { markFailed(serverID: serverID, message: "Stop state has no active operation.") }
            case .running, .failed:
                let task = beginStop(serverID: serverID)
                _ = try? await task.value
                return
            }
        }
    }

    /// One observed remote generation only. Awaiting its retirement must never
    /// loop onto a successor that a newer account resolver has admitted.
    private func beginRemoteRetirement(
        serverID: UUID
    ) -> Task<MCPClientSession?, Error>? {
        guard var slot = slots[serverID] else { return nil }
        switch slot.phase {
        case .starting, .stopping:
            slot.stopRequested = true
            slots[serverID] = slot
            if let task = slot.lifecycleTask {
                if slot.phase == .starting { task.cancel() }
                return task
            }
            return beginStop(serverID: serverID)
        case .running, .failed:
            return beginStop(serverID: serverID)
        case .stopped:
            return nil
        }
    }

    /// The controller fences tool admission as well as the settings UI while
    /// retiring the old endpoint and committing the original registry CAS.
    func updateRemoteSettings(
        for id: UUID, settings: MCPRemoteServerSettings
    ) async throws -> [MCPServerDescriptor] {
        let intent = remoteIntentRevisions[id, default: 0]
        guard settings.serverID == id,
              let current = try await registry.load().first(where: { $0.id == id }),
              current.remoteConfiguration == settings.expectedConfiguration else {
            throw MCPRemoteServerError.configurationChanged
        }
        try requireRemoteIntent(intent, serverID: id)
        try beginRemoteAdministration(id)
        defer { remoteAdministration.remove(id) }
        if let task = beginRemoteRetirement(serverID: id) { _ = try? await task.value }
        return try await registry.updateRemoteSettings(for: id, settings: settings)
    }

    func removeRemoteServer(id: UUID) async throws -> [MCPServerDescriptor] {
        let intent = remoteIntentRevisions[id, default: 0]
        guard let current = try await registry.load().first(where: { $0.id == id }),
              current.remoteConfiguration != nil else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        try requireRemoteIntent(intent, serverID: id)
        try beginRemoteAdministration(id)
        defer { remoteAdministration.remove(id) }
        if let task = beginRemoteRetirement(serverID: id) { _ = try? await task.value }
        let committed = try await registry.removeRemote(id: id)
        await catalog.forget(serverID: id, remoteRevision: nextRemoteCatalogRevision(id))
        slots.removeValue(forKey: id)
        remoteAuthorizations.removeValue(forKey: id)
        remoteServerIDs.remove(id)
        return committed
    }

    func revokeRemoteCredentials(
        for id: UUID, binding: MCPRemoteAuthorizationBinding
    ) async throws {
        let intent = remoteIntentRevisions[id, default: 0]
        guard let server = try await registry.load().first(where: { $0.id == id }),
              let configuration = server.remoteConfiguration else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        try binding.validate(for: configuration)
        let current = try await resolveRemoteBinding(
            for: server, expectedIdentity: binding.verifiedIdentity, requiresEnabled: false
        )
        try requireRemoteRevision(current.revision)
        try requireRemoteIntent(intent, serverID: id)
        try beginRemoteAdministration(id)
        defer { remoteAdministration.remove(id) }
        if let task = beginRemoteRetirement(serverID: id) { _ = try? await task.value }
        // Only this captured principal's credential is revoked, even if the host
        // replaces its resolver while the old connection is draining.
        do { try await binding.credentials.revoke() }
        catch is CancellationError { throw CancellationError() }
        catch { throw MCPRemoteServerError.operationFailed }
    }

    private func beginRemoteAdministration(_ id: UUID) throws {
        guard remoteAdministration.insert(id).inserted else {
            throw MCPRemoteServerError.configurationChanged
        }
        _ = advanceRemoteIntent(id)
    }

    private func advanceRemoteIntent(_ id: UUID) -> UInt64 {
        let revision = remoteIntentRevisions[id, default: 0] &+ 1
        remoteIntentRevisions[id] = revision
        return revision
    }

    private func requireRemoteIntent(_ revision: UInt64, serverID: UUID) throws {
        guard remoteIntentRevisions[serverID, default: 0] == revision else {
            throw MCPRemoteServerError.authorizationChanged
        }
    }

    private func requireRemoteAdmission(_ id: UUID) throws {
        guard !remoteAdministration.contains(id) else {
            throw MCPRemoteServerError.configurationChanged
        }
    }

    func stopAll() async {
        // Fence pre-slot resolver waits and capture all observed remote tasks
        // before the first await. A later account's successor is never chased.
        var retiring: [Task<MCPClientSession?, Error>] = []
        for serverID in remoteServerIDs {
            _ = advanceRemoteIntent(serverID)
            if let task = beginRemoteRetirement(serverID: serverID) { retiring.append(task) }
        }
        let localServerIDs = slots.compactMap { id, slot in
            !remoteServerIDs.contains(id)
                && (slot.phase != .stopped
                    || slot.session != nil
                    || slot.transport != nil
                    || slot.lifecycleTask != nil)
                ? id : nil
        }
        for task in retiring { _ = try? await task.value }
        for serverID in localServerIDs { await stop(serverID: serverID) }
    }

    func forgetInstalledServer(id: UUID) async {
        await stop(serverID: id)
        await catalog.forget(serverID: id, remoteRevision: nextRemoteCatalogRevision(id))
        slots.removeValue(forKey: id)
        remoteServerIDs.remove(id)
        remoteAuthorizations.removeValue(forKey: id)
    }

    func restart(_ server: MCPServerDescriptor) async throws {
        // Scoped business approval never grants remote lifecycle administration.
        if MCPRemoteToolConsentContext.requiresBoundRemoteConsent,
           server.remoteConfiguration != nil { throw MCPRemoteServerError.authorizationChanged }
        if server.remoteConfiguration != nil {
            remoteServerIDs.insert(server.id)
            let intent = advanceRemoteIntent(server.id)
            let retiring = beginRemoteRetirement(serverID: server.id)
            let binding = try await resolveRemoteBinding(for: server, expectedIdentity: nil)
            try requireRemoteRevision(binding.revision)
            try requireRemoteAdmission(server.id)
            try requireRemoteIntent(intent, serverID: server.id)
            if let retiring { _ = try? await retiring.value }
            try requireRemoteRevision(binding.revision)
            try requireRemoteIntent(intent, serverID: server.id)
            _ = try await ensureRunning(
                server, reason: .diagnostics,
                expectedRemoteIdentity: binding.binding.verifiedIdentity
            )
            return
        }
        while true {
            let slot = slots[server.id] ?? MCPServerRuntimeSlot()
            if let task = slot.lifecycleTask {
                if slot.lifecycleKind == .restart {
                    _ = try await task.value
                    return
                }
                _ = try? await task.value
                continue
            }
            _ = try await beginRestart(server).value
            return
        }
    }

    func refreshTools(_ server: MCPServerDescriptor) async throws {
        do {
            let session = try await ensureRunning(server, reason: .refreshTools)
            try requireScopedRemoteToolConsent(for: server)
            let generation = slots[server.id]?.generation
            let authorization = remoteAuthorizations[server.id]
            let tools = try await session.refreshTools()
            try requireScopedRemoteToolConsent(for: server)
            try await validateRemoteResult(session, server: server)
            try requireScopedRemoteToolConsent(for: server)
            guard generation == slots[server.id]?.generation,
                  slots[server.id]?.phase == .running,
                  slots[server.id]?.session === session else { return }
            if let authorization {
                try requireRemoteAuthorization(authorization, serverID: server.id)
            }
            let catalogRevision = nextRemoteCatalogRevision(server.id)
            let registered = await catalog.replace(
                server: server, tools: tools, remoteRevision: catalogRevision
            )
            try requireScopedRemoteToolConsent(for: server)
            guard generation == slots[server.id]?.generation,
                  slots[server.id]?.phase == .running,
                  slots[server.id]?.session === session else { return }
            if let authorization {
                try requireRemoteAuthorization(authorization, serverID: server.id)
            }
            if isCurrentRemoteCatalogRevision(catalogRevision, serverID: server.id) {
                updateToolCount(registered.count, serverID: server.id)
            }
        } catch {
            throw safeRemoteError(error, for: server)
        }
    }

    func toolDescriptors(serverIDs: Set<UUID>) async throws -> [MCPToolDescriptor] {
        let result = await resolveToolDescriptors(serverIDs: serverIDs)
        if result.descriptors.isEmpty, let failure = result.failures.first {
            throw MCPError.runtimeStartFailed(failure.message)
        }
        return result.descriptors
    }

    func resolveToolDescriptors(serverIDs: Set<UUID>) async -> MCPToolResolutionResult {
        let installedServers: [MCPServerDescriptor]
        do {
            installedServers = try await registry.load()
        } catch {
            return MCPToolResolutionResult(
                descriptors: [],
                failures: serverIDs.map { serverID in
                    MCPServerResolutionFailure(
                        serverID: serverID,
                        packageName: "<registry unavailable>",
                        displayName: "MCP server",
                        errorCode: MCPServerFailureKind.registryMigrationFailed.rawValue,
                        message: error.localizedDescription
                    )
                }
            )
        }

        let selected = installedServers.filter {
            serverIDs.contains($0.id) && $0.isGloballyEnabled
        }
        var descriptors: [MCPToolDescriptor] = []
        var failures: [MCPServerResolutionFailure] = []
        for server in selected {
            do {
                try requireScopedRemoteToolConsent(for: server)
                let session = try await ensureRunning(server, reason: .chatToolSchema)
                try requireScopedRemoteToolConsent(for: server)
                let serverDescriptors = await catalog.descriptors(serverIDs: [server.id])
                try requireScopedRemoteToolConsent(for: server)
                try await validateRemoteResult(session, server: server)
                try requireScopedRemoteToolConsent(for: server)
                descriptors.append(contentsOf: serverDescriptors)
            } catch {
                failures.append(resolutionFailure(server: server, error: error))
            }
        }
        let selectedIDs = Set(selected.map(\.id))
        for missingID in serverIDs.subtracting(selectedIDs) {
            failures.append(
                MCPServerResolutionFailure(
                    serverID: missingID,
                    packageName: "<not installed>",
                    displayName: "MCP server",
                    errorCode: "mcp_server_not_found",
                    message: MCPError.serverNotFound.localizedDescription
                )
            )
        }
        return MCPToolResolutionResult(
            descriptors: descriptors.sorted { $0.exposedName < $1.exposedName },
            failures: failures.sorted { $0.serverID.uuidString < $1.serverID.uuidString }
        )
    }

    func call(
        serverID: UUID,
        toolName: String,
        argumentsJSON: String
    ) async throws -> MCPToolCallOutput {
        try await call(serverID: serverID, toolName: toolName, argumentsJSON: argumentsJSON,
            expectedDescriptor: nil, beforeDispatch: nil)
    }

    func call(
        serverID: UUID,
        toolName: String,
        argumentsJSON: String,
        expectedDescriptor: MCPToolDescriptor? = nil,
        beforeDispatch: (@Sendable () async throws -> Void)? = nil
    ) async throws -> MCPToolCallOutput {
        guard let server = try await registry.load().first(where: {
            $0.id == serverID
        }), server.isGloballyEnabled else {
            throw MCPError.serverNotFound
        }
        try requireScopedRemoteToolConsent(for: server)
        do {
            let session = try await ensureRunning(server, reason: .toolCall)
            try requireScopedRemoteToolConsent(for: server)
            guard let generation = slots[server.id]?.generation else { throw CancellationError() }
            let initialDescriptor = await catalog.liveDescriptor(serverID: serverID, toolName: toolName)
            try requireScopedRemoteToolConsent(for: server)
            if initialDescriptor == nil {
                let generation = slots[server.id]?.generation
                let authorization = remoteAuthorizations[server.id]
                let tools = try await session.refreshTools()
                try requireScopedRemoteToolConsent(for: server)
                try await validateRemoteResult(session, server: server)
                try requireScopedRemoteToolConsent(for: server)
                guard generation == slots[server.id]?.generation,
                      slots[server.id]?.phase == .running,
                      slots[server.id]?.session === session else {
                    throw MCPError.runtimeStartFailed(
                        "The server changed while its tools were refreshing."
                    )
                }
                if let authorization {
                    try requireRemoteAuthorization(authorization, serverID: server.id)
                }
                let catalogRevision = nextRemoteCatalogRevision(server.id)
                let registered = await catalog.replace(
                    server: server, tools: tools, remoteRevision: catalogRevision
                )
                try requireScopedRemoteToolConsent(for: server)
                guard generation == slots[server.id]?.generation,
                      slots[server.id]?.phase == .running,
                      slots[server.id]?.session === session else {
                    throw CancellationError()
                }
                if let authorization {
                    try requireRemoteAuthorization(authorization, serverID: server.id)
                }
                if isCurrentRemoteCatalogRevision(catalogRevision, serverID: server.id) {
                    updateToolCount(registered.count, serverID: server.id)
                }
            }
            guard let descriptor = await catalog.liveDescriptor(
                serverID: serverID, toolName: toolName
            ) else { throw MCPError.toolNotFound }
            try requireScopedRemoteToolConsent(for: server)
            if let expectedDescriptor, descriptor != expectedDescriptor { throw MCPError.toolNotFound }
            try await validateRemoteResult(session, server: server)
            try requireScopedRemoteToolConsent(for: server)
            let validateRemoteSubmission: (@Sendable () async throws -> Void)?
            if server.remoteConfiguration != nil,
               MCPRemoteToolConsentContext.originalMCPServerID == server.id {
                guard let validate = MCPRemoteToolConsentContext.validateOriginalDispatch else {
                    throw MCPRemoteServerError.authorizationChanged
                }
                // Bind the exact original arguments and route to this tools/call.
                // The credential owner invokes this after its last refresh await;
                // no new token request or business-argument projection occurs here.
                validateRemoteSubmission = { [weak self] in
                    guard let self else { throw CancellationError() }
                    try await self.validateOriginalToolDispatch(
                        session, server: server, generation: generation, descriptor: descriptor)
                    try await validate(argumentsJSON)
                }
            } else {
                validateRemoteSubmission = nil
            }
            let result = try await MCPRemoteToolConsentContext.$validateOriginalRemoteSubmission.withValue(
                validateRemoteSubmission
            ) {
                try await session.call(
                    name: descriptor.originalName, argumentsJSON: argumentsJSON,
                    expectedDescriptor: descriptor,
                    beforeDispatch: { [weak self] in
                        guard let self else { throw CancellationError() }
                        try await beforeDispatch?()
                        try await self.validateOriginalToolDispatch(
                            session, server: server, generation: generation, descriptor: descriptor)
                        // Preserve the original approval/schema check at the SDK
                        // boundary as well as the later credential-return boundary.
                        if MCPRemoteToolConsentContext.originalMCPServerID == server.id {
                            guard let validate = MCPRemoteToolConsentContext.validateOriginalDispatch else {
                                throw MCPRemoteServerError.authorizationChanged
                            }
                            try await validate(argumentsJSON)
                        }
                    }
                )
            }
            try requireScopedRemoteToolConsent(for: server)
            try await validateRemoteResult(session, server: server)
            try requireScopedRemoteToolConsent(for: server)
            return result
        } catch {
            throw safeRemoteError(error, for: server)
        }
    }

    /// The original prepared tool can await consent or host validation. Recheck
    /// the same controller slot, current principal and exact catalog afterwards.
    private func validateOriginalToolDispatch(
        _ session: MCPClientSession, server: MCPServerDescriptor,
        generation: UInt64, descriptor: MCPToolDescriptor
    ) async throws {
        try requireScopedRemoteToolConsent(for: server)
        let owner = RuntimeUserOperation.current
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard slots[server.id]?.phase == .running,
              slots[server.id]?.generation == generation,
              slots[server.id]?.session === session else { throw CancellationError() }
        try await validateRemoteResult(session, server: server)
        try requireScopedRemoteToolConsent(for: server)
        guard slots[server.id]?.phase == .running,
              slots[server.id]?.generation == generation,
              slots[server.id]?.session === session else { throw CancellationError() }
        guard await catalog.liveDescriptor(serverID: server.id,
            toolName: descriptor.originalName) == descriptor else { throw MCPError.toolNotFound }
        try requireScopedRemoteToolConsent(for: server)
        try await validateRemoteResult(session, server: server)
        try requireScopedRemoteToolConsent(for: server)
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard slots[server.id]?.phase == .running,
              slots[server.id]?.generation == generation,
              slots[server.id]?.session === session else { throw CancellationError() }
    }

    /// Reads an already-running original admission. Consent preparation never
    /// starts a server, a Node worker, an OAuth browser or a second credential owner.
    func remoteToolConsent(serverID: UUID) async throws -> MCPRemoteToolConsent? {
        guard let server = try await registry.load().first(where: { $0.id == serverID }),
              server.isGloballyEnabled else { throw MCPError.serverNotFound }
        guard server.remoteConfiguration != nil else { return nil }
        guard let authorization = remoteAuthorizations[serverID],
              let slot = slots[serverID], slot.phase == .running,
              let session = slot.session else { throw MCPRemoteServerError.authorizationChanged }
        try requireRemoteAuthorization(authorization, serverID: serverID)
        try await validateRemoteResult(session, server: server)
        try requireRemoteAuthorization(authorization, serverID: serverID)
        guard slots[serverID]?.phase == .running,
              slots[serverID]?.session === session else { throw MCPRemoteServerError.authorizationChanged }
        return try remoteToolConsent(serverID: serverID, authorization: authorization)
    }

    private func remoteToolConsent(
        serverID: UUID, authorization: MCPRemoteSessionAuthorization
    ) throws -> MCPRemoteToolConsent {
        try .init(controllerID: remoteConsentControllerID, serverID: serverID,
            generation: authorization.generation,
            authorizationRevision: authorization.revision,
            intentRevision: authorization.intentRevision,
            configuration: authorization.configuration, verifiedIdentity: authorization.identity)
    }

    private func requireScopedRemoteToolConsent(for server: MCPServerDescriptor) throws {
        guard MCPRemoteToolConsentContext.requiresBoundRemoteConsent else { return }
        guard server.remoteConfiguration != nil else {
            guard MCPRemoteToolConsentContext.expected == nil else {
                throw MCPRemoteServerError.authorizationChanged
            }
            return
        }
        guard let expected = MCPRemoteToolConsentContext.expected,
              expected.serverID == server.id,
              expected.configuration == server.remoteConfiguration,
              let authorization = remoteAuthorizations[server.id],
              slots[server.id]?.phase == .running else {
            throw MCPRemoteServerError.authorizationChanged
        }
        try requireRemoteAuthorization(authorization, serverID: server.id)
        guard try remoteToolConsent(serverID: server.id, authorization: authorization) == expected else {
            throw MCPRemoteServerError.authorizationChanged
        }
    }

    func capabilities(serverID: UUID) async throws -> MCP.Server.Capabilities {
        try await contentOperation(serverID: serverID) { try await $0.capabilities() }
    }

    func resources(serverID: UUID, cursor: String?) async throws -> MCP.ListResources.Result {
        try await contentOperation(serverID: serverID) { try await $0.resources(cursor: cursor) }
    }

    func resourceTemplates(serverID: UUID, cursor: String?) async throws -> MCP.ListResourceTemplates.Result {
        try await contentOperation(serverID: serverID) { try await $0.resourceTemplates(cursor: cursor) }
    }

    func readResource(serverID: UUID, uri: String) async throws -> MCP.ReadResource.Result {
        try await contentOperation(serverID: serverID) { try await $0.readResource(uri: uri) }
    }

    func prompts(serverID: UUID, cursor: String?) async throws -> MCP.ListPrompts.Result {
        try await contentOperation(serverID: serverID) { try await $0.prompts(cursor: cursor) }
    }

    func prompt(serverID: UUID, name: String, arguments: [String: String]?) async throws -> MCP.GetPrompt.Result {
        try await contentOperation(serverID: serverID) { try await $0.prompt(name: name, arguments: arguments) }
    }

    /// Use the current installed descriptor and the existing lifecycle slot.
    /// No content cache can publish a response from a stopped/replaced session.
    private func contentOperation<Result: Sendable>(
        serverID: UUID, _ operation: @Sendable (MCPClientSession) async throws -> Result
    ) async throws -> Result {
        let owner = RuntimeUserOperation.current
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard let server = try await registry.load().first(where: { $0.id == serverID }),
              server.isGloballyEnabled else { throw MCPError.serverNotFound }
        try requireScopedRemoteToolConsent(for: server)
        let session = try await ensureRunning(server, reason: .diagnostics)
        try requireScopedRemoteToolConsent(for: server)
        let generation = slots[serverID]?.generation
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard slots[serverID]?.phase == .running, slots[serverID]?.session === session else {
            throw MCPError.runtimeStartFailed("The MCP server changed before content retrieval.")
        }
        let result: Result
        do { result = try await operation(session) }
        catch { throw safeRemoteError(error, for: server) }
        try requireScopedRemoteToolConsent(for: server)
        try await validateRemoteResult(session, server: server)
        try requireScopedRemoteToolConsent(for: server)
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard slots[serverID]?.phase == .running,
              slots[serverID]?.generation == generation,
              slots[serverID]?.session === session else {
            throw MCPError.runtimeStartFailed("The MCP server changed during content retrieval.")
        }
        return result
    }

    private func beginStart(
        _ server: MCPServerDescriptor,
        reason: MCPActivationReason,
        expectedRemoteIdentity: HanlinBridgeOAuthVerifiedIdentity? = nil,
        remoteIntentRevision: UInt64? = nil
    ) -> Task<MCPClientSession?, Error> {
        if server.remoteConfiguration != nil { remoteServerIDs.insert(server.id) }
        let admissionRevision = server.remoteConfiguration == nil ? nil
            : (remoteIntentRevision ?? remoteIntentRevisions[server.id, default: 0])
        var slot = slots[server.id] ?? MCPServerRuntimeSlot()
        slot.generation &+= 1
        slot.phase = .starting
        slot.stopRequested = false
        slot.lastError = nil
        slot.failure = nil
        let generation = slot.generation
        let operationID = UUID()
        slot.lifecycleOperationID = operationID
        slot.lifecycleKind = .start
        let task = Task { [weak self] () throws -> MCPClientSession? in
            guard let self else { throw CancellationError() }
            return try await self.performStart(
                server,
                reason: reason,
                generation: generation,
                operationID: operationID,
                expectedRemoteIdentity: expectedRemoteIdentity,
                remoteIntentRevision: admissionRevision
            )
        }
        slot.lifecycleTask = task
        slots[server.id] = slot
        return task
    }

    private func beginStop(serverID: UUID) -> Task<MCPClientSession?, Error> {
        var slot = slots[serverID] ?? MCPServerRuntimeSlot()
        slot.phase = .stopping
        slot.stopRequested = true
        let generation = slot.generation
        let operationID = UUID()
        slot.lifecycleOperationID = operationID
        slot.lifecycleKind = .stop
        let task = Task { [weak self] () throws -> MCPClientSession? in
            guard let self else { throw CancellationError() }
            await self.performStop(
                serverID: serverID,
                generation: generation,
                operationID: operationID
            )
            return nil
        }
        slot.lifecycleTask = task
        slots[serverID] = slot
        return task
    }

    private func beginRestart(_ server: MCPServerDescriptor) -> Task<MCPClientSession?, Error> {
        var slot = slots[server.id] ?? MCPServerRuntimeSlot()
        slot.generation &+= 1
        slot.phase = .stopping
        slot.stopRequested = false
        slot.lastError = nil
        slot.failure = nil
        let generation = slot.generation
        let operationID = UUID()
        slot.lifecycleOperationID = operationID
        slot.lifecycleKind = .restart
        let task = Task { [weak self] () throws -> MCPClientSession? in
            guard let self else { throw CancellationError() }
            return try await self.performRestart(
                server,
                generation: generation,
                operationID: operationID
            )
        }
        slot.lifecycleTask = task
        slots[server.id] = slot
        return task
    }

    private func performStart(
        _ server: MCPServerDescriptor,
        reason: MCPActivationReason,
        generation: UInt64,
        operationID: UUID,
        expectedRemoteIdentity: HanlinBridgeOAuthVerifiedIdentity? = nil,
        remoteIntentRevision: UInt64? = nil
    ) async throws -> MCPClientSession {
        var pendingSession: MCPClientSession?
        var remoteAuthorization: MCPRemoteSessionAuthorization?
        do {
            let activeServer: MCPServerDescriptor
            let transport: any MCPManagedTransport
            if let configuration = server.remoteConfiguration {
                guard let remoteIntentRevision else { throw CancellationError() }
                try requireRemoteIntent(remoteIntentRevision, serverID: server.id)
                let resolved = try await resolveRemoteBinding(
                    for: server, expectedIdentity: expectedRemoteIdentity
                )
                guard isCurrent(
                    serverID: server.id, generation: generation, operationID: operationID
                ), slots[server.id]?.stopRequested == false else {
                    throw CancellationError()
                }
                try requireRemoteIntent(remoteIntentRevision, serverID: server.id)
                let authorization = MCPRemoteSessionAuthorization(
                    generation: generation,
                    revision: resolved.revision,
                    intentRevision: remoteIntentRevision,
                    configuration: configuration,
                    identity: resolved.binding.verifiedIdentity
                )
                let credentials = MCPRuntimeRemoteCredentials(
                    token: { [weak self] resource in
                        guard let self else { throw CancellationError() }
                        return try await self.remoteAccessToken(
                            for: server, resource: resource, authorization: authorization
                        )
                    },
                    revokeToken: { try await resolved.binding.credentials.revoke() }
                )
                transport = try MCPRemoteHTTPTransport(
                    serverID: server.id, endpoint: configuration.endpoint, credentials: credentials,
                    exchangeFactory: remoteExchangeFactory
                )
                activeServer = server
                remoteAuthorization = authorization
            } else {
                let prepared = try await prepareServerForStart(server)
                activeServer = prepared.descriptor
                let connection = try await runtime.ensureRunning()
                var secretValues: [String: String] = [:]
                for variable in activeServer.environment where variable.isEnabled {
                    if let reference = variable.secretReference {
                        let secret = try await secrets.value(reference: reference)
                        secretValues[reference] = secret
                    }
                }
                let inheritedEnvironment = try await runtimeEnvironment.resolved(
                    scopes: [.shared, .node, .mcpServer(activeServer.id)]
                )
                let configuration = try MCPServerConfiguration.make(
                    descriptor: activeServer,
                    resolvedPaths: prepared.paths,
                    secrets: secretValues,
                    environment: inheritedEnvironment
                )
                transport = EmbeddedNodeMCPTransport(server: configuration, connection: connection)
            }
            let session = MCPClientSession(server: activeServer, transport: transport)
            pendingSession = session

            guard installPendingResources(
                session: session,
                transport: transport,
                serverID: server.id,
                generation: generation,
                operationID: operationID
            ) else {
                throw CancellationError()
            }

            if let remoteAuthorization {
                remoteAuthorizations[server.id] = remoteAuthorization
                try requireRemoteAuthorization(remoteAuthorization, serverID: server.id)
            }
            let tools = try await session.connect()
            let serverArtwork = await session.declaredServerArtwork
            if let remoteAuthorization {
                let resolved = try await resolveRemoteBinding(
                    for: server, expectedIdentity: remoteAuthorization.identity
                )
                guard resolved.revision == remoteAuthorization.revision else {
                    throw MCPRemoteServerError.authorizationChanged
                }
                try requireRemoteAuthorization(remoteAuthorization, serverID: server.id)
            }
            guard isCurrent(serverID: server.id, generation: generation, operationID: operationID),
                  slots[server.id]?.stopRequested == false else {
                throw CancellationError()
            }
            let registered = await catalog.replace(
                server: activeServer, tools: tools, remoteRevision: nextRemoteCatalogRevision(server.id)
            )
            guard isCurrent(
                serverID: server.id, generation: generation, operationID: operationID
            ), slots[server.id]?.stopRequested == false else {
                throw CancellationError()
            }
            if let remoteAuthorization {
                try requireRemoteAuthorization(remoteAuthorization, serverID: server.id)
            }
            let toolTask = Task { [weak self, session] in
                for await _ in session.toolListChanges {
                    await self?.handleToolListChanged(
                        serverID: server.id,
                        generation: generation
                    )
                }
            }
            completeStart(
                session: session,
                toolTask: toolTask,
                presentationIcons: serverArtwork,
                toolCount: registered.count,
                serverID: server.id,
                generation: generation,
                operationID: operationID
            )
            installTerminationObserver(
                transport: transport,
                session: session,
                serverID: server.id,
                generation: generation
            )
            await MCPTraceLogger.shared.log("server_started", fields: [
                "serverID": server.id.uuidString,
                "generation": "\(generation)",
                "reason": reason.rawValue
            ])
            return session
        } catch {
            let reportedError: Error
            if server.remoteConfiguration != nil,
               !(error is MCPRemoteServerError), !(error is CancellationError) {
                reportedError = MCPRemoteServerError.connectionFailed
            } else {
                reportedError = error
            }
            if let pendingSession { await pendingSession.disconnect() }
            if isCurrent(
                serverID: server.id, generation: generation, operationID: operationID
            ) {
                await catalog.remove(
                    serverID: server.id, remoteRevision: nextRemoteCatalogRevision(server.id)
                )
            }
            failStart(
                serverID: server.id,
                generation: generation,
                operationID: operationID,
                error: reportedError
            )
            throw reportedError
        }
    }

    private func performStop(
        serverID: UUID,
        generation: UInt64,
        operationID: UUID
    ) async {
        let resources = resourcesForStop(
            serverID: serverID,
            generation: generation,
            operationID: operationID
        )
        resources.toolTask?.cancel()
        resources.terminationTask?.cancel()
        if let session = resources.session { await session.disconnect() }
        guard isCurrent(
            serverID: serverID, generation: generation, operationID: operationID
        ) else { return }
        await catalog.remove(
            serverID: serverID, remoteRevision: nextRemoteCatalogRevision(serverID)
        )
        completeStop(
            serverID: serverID,
            generation: generation,
            operationID: operationID
        )
    }

    private func performRestart(
        _ server: MCPServerDescriptor,
        generation: UInt64,
        operationID: UUID
    ) async throws -> MCPClientSession {
        let resources = resourcesForStop(
            serverID: server.id,
            generation: generation,
            operationID: operationID
        )
        resources.toolTask?.cancel()
        resources.terminationTask?.cancel()
        if let session = resources.session { await session.disconnect() }
        await catalog.remove(
                    serverID: server.id, remoteRevision: nextRemoteCatalogRevision(server.id)
                )
        guard prepareRestartStart(
            serverID: server.id,
            generation: generation,
            operationID: operationID
        ) else {
            completeStop(
                serverID: server.id,
                generation: generation,
                operationID: operationID
            )
            throw CancellationError()
        }
        return try await performStart(
            server,
            reason: .diagnostics,
            generation: generation,
            operationID: operationID
        )
    }

    private func installPendingResources(
        session: MCPClientSession,
        transport: any MCPManagedTransport,
        serverID: UUID,
        generation: UInt64,
        operationID: UUID
    ) -> Bool {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID) else {
            return false
        }
        slots[serverID]?.session = session
        slots[serverID]?.transport = transport
        return true
    }

    private func completeStart(
        session: MCPClientSession,
        toolTask: Task<Void, Never>,
        presentationIcons: HanlinToolIconSet?,
        toolCount: Int,
        serverID: UUID,
        generation: UInt64,
        operationID: UUID
    ) {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID) else {
            toolTask.cancel()
            return
        }
        slots[serverID]?.session = session
        slots[serverID]?.presentationIcons = presentationIcons
        slots[serverID]?.toolChangeTask = toolTask
        slots[serverID]?.phase = .running
        slots[serverID]?.startedAt = .now
        slots[serverID]?.lastError = nil
        slots[serverID]?.failure = nil
        slots[serverID]?.lifecycleTask = nil
        slots[serverID]?.lifecycleOperationID = nil
        slots[serverID]?.lifecycleKind = nil
        slots[serverID]?.stopRequested = false
        updateToolCount(toolCount, serverID: serverID)
    }

    private func failStart(
        serverID: UUID,
        generation: UInt64,
        operationID: UUID,
        error: Error
    ) {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID) else {
            return
        }
        let stopped = slots[serverID]?.stopRequested == true || error is CancellationError
        remoteAuthorizations.removeValue(forKey: serverID)
        slots[serverID]?.phase = stopped ? .stopped : .failed
        slots[serverID]?.session = nil
        slots[serverID]?.transport = nil
        slots[serverID]?.toolChangeTask = nil
        slots[serverID]?.terminationTask?.cancel()
        slots[serverID]?.terminationTask = nil
        slots[serverID]?.toolCount = 0
        slots[serverID]?.lifecycleTask = nil
        slots[serverID]?.lifecycleOperationID = nil
        slots[serverID]?.lifecycleKind = nil
        if stopped {
            slots[serverID]?.stoppedAt = .now
        }
        slots[serverID]?.lastError = stopped ? nil : error.localizedDescription
        slots[serverID]?.failure = stopped ? nil : failure(for: error)
    }

    private func resourcesForStop(
        serverID: UUID,
        generation: UInt64,
        operationID: UUID
    ) -> (
        session: MCPClientSession?,
        toolTask: Task<Void, Never>?,
        terminationTask: Task<Void, Never>?
    ) {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID) else {
            return (nil, nil, nil)
        }
        return (
            slots[serverID]?.session,
            slots[serverID]?.toolChangeTask,
            slots[serverID]?.terminationTask
        )
    }

    private func completeStop(serverID: UUID, generation: UInt64, operationID: UUID) {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID) else {
            return
        }
        slots[serverID]?.session = nil
        slots[serverID]?.transport = nil
        slots[serverID]?.toolChangeTask = nil
        slots[serverID]?.terminationTask = nil
        slots[serverID]?.toolCount = 0
        slots[serverID]?.phase = .stopped
        remoteAuthorizations.removeValue(forKey: serverID)
        slots[serverID]?.stoppedAt = .now
        slots[serverID]?.lastError = nil
        slots[serverID]?.failure = nil
        slots[serverID]?.lifecycleTask = nil
        slots[serverID]?.lifecycleOperationID = nil
        slots[serverID]?.lifecycleKind = nil
        slots[serverID]?.stopRequested = false
    }

    private func prepareRestartStart(
        serverID: UUID,
        generation: UInt64,
        operationID: UUID
    ) -> Bool {
        guard isCurrent(serverID: serverID, generation: generation, operationID: operationID),
              slots[serverID]?.stopRequested == false else {
            return false
        }
        slots[serverID]?.session = nil
        slots[serverID]?.transport = nil
        slots[serverID]?.toolChangeTask = nil
        slots[serverID]?.terminationTask = nil
        slots[serverID]?.phase = .starting
        return true
    }

    private func isCurrent(serverID: UUID, generation: UInt64, operationID: UUID) -> Bool {
        slots[serverID]?.generation == generation
            && slots[serverID]?.lifecycleOperationID == operationID
    }

    private func markFailed(serverID: UUID, message: String) {
        var slot = slots[serverID] ?? MCPServerRuntimeSlot()
        slot.phase = .failed
        slot.lastError = message
        slot.failure = MCPServerFailure(kind: .runtimeFailure, message: message)
        slot.lifecycleTask = nil
        slot.lifecycleOperationID = nil
        slot.lifecycleKind = nil
        slots[serverID] = slot
    }

    private func updateToolCount(_ count: Int, serverID: UUID) {
        // Tool count lives in the transient status/catalog. Lifecycle operations
        // deliberately do not write the persistent descriptor.
        slots[serverID]?.toolCount = count
    }

    private func installTerminationObserver(
        transport: any MCPManagedTransport,
        session: MCPClientSession,
        serverID: UUID,
        generation: UInt64
    ) {
        guard slots[serverID]?.generation == generation,
              slots[serverID]?.phase == .running,
              slots[serverID]?.session === session else { return }
        let task = Task { [weak self, transport] in
            for await termination in transport.unexpectedTerminations {
                await self?.handleUnexpectedTermination(
                    serverID: serverID,
                    generation: generation,
                    message: termination.message
                )
            }
        }
        slots[serverID]?.terminationTask = task
    }

    private func handleUnexpectedTermination(
        serverID: UUID,
        generation: UInt64,
        message: String
    ) {
        guard var slot = slots[serverID],
              slot.generation == generation,
              slot.phase == .running,
              slot.lifecycleTask == nil else { return }
        let operationID = UUID()
        slot.phase = .stopping
        slot.lastError = message
        slot.failure = MCPServerFailure(kind: .runtimeFailure, message: message)
        slot.lifecycleOperationID = operationID
        slot.lifecycleKind = .stop
        slot.terminationTask = nil
        let task = Task { [weak self] () throws -> MCPClientSession? in
            guard let self else { throw CancellationError() }
            await self.performFailureCleanup(
                serverID: serverID,
                generation: generation,
                operationID: operationID,
                message: message
            )
            return nil
        }
        slot.lifecycleTask = task
        slots[serverID] = slot
    }

    private func performFailureCleanup(
        serverID: UUID,
        generation: UInt64,
        operationID: UUID,
        message: String
    ) async {
        let resources = resourcesForStop(
            serverID: serverID,
            generation: generation,
            operationID: operationID
        )
        resources.toolTask?.cancel()
        if let session = resources.session { await session.disconnect() }
        guard isCurrent(
            serverID: serverID, generation: generation, operationID: operationID
        ) else { return }
        await catalog.remove(
            serverID: serverID, remoteRevision: nextRemoteCatalogRevision(serverID)
        )
        guard isCurrent(
            serverID: serverID,
            generation: generation,
            operationID: operationID
        ) else { return }
        slots[serverID]?.session = nil
        slots[serverID]?.transport = nil
        slots[serverID]?.toolChangeTask = nil
        slots[serverID]?.terminationTask = nil
        slots[serverID]?.toolCount = 0
        slots[serverID]?.phase = .failed
        remoteAuthorizations.removeValue(forKey: serverID)
        slots[serverID]?.lastError = message
        slots[serverID]?.failure = MCPServerFailure(kind: .runtimeFailure, message: message)
        slots[serverID]?.lifecycleTask = nil
        slots[serverID]?.lifecycleOperationID = nil
        slots[serverID]?.lifecycleKind = nil
        slots[serverID]?.stoppedAt = .now
    }

    private func handleToolListChanged(serverID: UUID, generation: UInt64) async {
        guard slots[serverID]?.generation == generation,
              slots[serverID]?.phase == .running,
              let session = slots[serverID]?.session,
              let server = try? await registry.load().first(where: { $0.id == serverID }) else {
            return
        }
        let authorization = remoteAuthorizations[serverID]
        do {
            let tools = try await session.refreshTools()
            try await validateRemoteResult(session, server: server)
            guard slots[serverID]?.generation == generation,
                  slots[serverID]?.phase == .running,
                  slots[serverID]?.session === session else { return }
            if let authorization {
                try requireRemoteAuthorization(authorization, serverID: serverID)
            }
            let catalogRevision = nextRemoteCatalogRevision(serverID)
            let registered = await catalog.replace(
                server: server, tools: tools, remoteRevision: catalogRevision
            )
            guard slots[serverID]?.generation == generation,
                  slots[serverID]?.phase == .running,
                  slots[serverID]?.session === session else { return }
            if let authorization {
                try requireRemoteAuthorization(authorization, serverID: serverID)
            }
            if isCurrentRemoteCatalogRevision(catalogRevision, serverID: serverID) {
                slots[serverID]?.toolCount = registered.count
            }
        } catch {
            guard slots[serverID]?.generation == generation,
                  slots[serverID]?.phase == .running,
                  slots[serverID]?.session === session else { return }
            let reported = safeRemoteError(error, for: server)
            slots[serverID]?.lastError = reported.localizedDescription
            slots[serverID]?.failure = failure(for: reported)
        }
    }

    private func nextRemoteCatalogRevision(_ serverID: UUID) -> UInt64? {
        guard remoteServerIDs.contains(serverID) else { return nil }
        let revision = remoteCatalogRevisions[serverID, default: 0] &+ 1
        remoteCatalogRevisions[serverID] = revision
        return revision
    }

    private func isCurrentRemoteCatalogRevision(
        _ revision: UInt64?, serverID: UUID
    ) -> Bool {
        guard let revision else { return true }
        return remoteCatalogRevisions[serverID] == revision
    }

    private func safeRemoteError(_ error: Error, for server: MCPServerDescriptor) -> Error {
        guard server.remoteConfiguration != nil else { return error }
        if error is CancellationError || error is MCPRemoteServerError
            || error is MCPRemoteTransportError { return error }
        // JSON-RPC error text is untrusted remote content, not settings/log text.
        return MCPRemoteServerError.operationFailed
    }

    private func requireRemoteRevision(_ revision: UInt64) throws {
        guard !remoteAuthorizationIsChanging,
              remoteCredentialResolver != nil,
              revision == remoteAuthorizationRevision else {
            throw MCPRemoteServerError.authorizationChanged
        }
    }

    private func resolveRemoteBinding(
        for server: MCPServerDescriptor,
        expectedIdentity: HanlinBridgeOAuthVerifiedIdentity?,
        requiresEnabled: Bool = true
    ) async throws -> MCPResolvedRemoteBinding {
        guard let configuration = server.remoteConfiguration else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        try requireRemoteAdmission(server.id)
        guard !remoteAuthorizationIsChanging else {
            throw MCPRemoteServerError.authorizationChanged
        }
        guard let resolver = remoteCredentialResolver else {
            throw MCPRemoteServerError.requiresLinking
        }
        let revision = remoteAuthorizationRevision
        let binding: MCPRemoteAuthorizationBinding
        do {
            binding = try await resolver(server.id, configuration)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as MCPRemoteServerError {
            throw error
        } catch {
            // Host closures may throw errors containing private issuer data.
            throw MCPRemoteServerError.requiresLinking
        }
        try Task.checkCancellation()
        try requireRemoteRevision(revision)
        try requireRemoteAdmission(server.id)
        try binding.validate(for: configuration)
        if let expectedIdentity,
           !MCPRemoteSessionAuthorization.sameIdentity(
               binding.verifiedIdentity, expectedIdentity
           ) {
            throw MCPRemoteServerError.identityMismatch
        }
        let persisted: MCPServerDescriptor?
        do {
            persisted = try await registry.load().first { $0.id == server.id }
        } catch {
            throw MCPRemoteServerError.configurationChanged
        }
        try requireRemoteRevision(revision)
        try requireRemoteAdmission(server.id)
        guard let persisted, !requiresEnabled || persisted.isGloballyEnabled,
              persisted.remoteConfiguration == configuration else {
            throw MCPRemoteServerError.configurationChanged
        }
        return MCPResolvedRemoteBinding(revision: revision, binding: binding)
    }

    private func requireRemoteAuthorization(
        _ authorization: MCPRemoteSessionAuthorization, serverID: UUID
    ) throws {
        try requireRemoteRevision(authorization.revision)
        try requireRemoteAdmission(serverID)
        try requireRemoteIntent(authorization.intentRevision, serverID: serverID)
        guard let current = remoteAuthorizations[serverID],
              current.generation == authorization.generation,
              current.revision == authorization.revision,
              current.intentRevision == authorization.intentRevision,
              current.configuration == authorization.configuration,
              MCPRemoteSessionAuthorization.sameIdentity(current.identity, authorization.identity),
              let slot = slots[serverID],
              slot.generation == authorization.generation,
              slot.phase == .starting || slot.phase == .running,
              !slot.stopRequested else {
            throw MCPRemoteServerError.authorizationChanged
        }
    }

    private func requireAcquiredRemoteSession(
        _ session: MCPClientSession, server: MCPServerDescriptor,
        binding: MCPResolvedRemoteBinding
    ) throws {
        do {
            guard let authorization = remoteAuthorizations[server.id],
                  slots[server.id]?.phase == .running,
                  slots[server.id]?.session === session,
                  authorization.revision == binding.revision,
                  authorization.configuration == server.remoteConfiguration,
                  MCPRemoteSessionAuthorization.sameIdentity(
                      authorization.identity, binding.binding.verifiedIdentity
                  ) else {
                throw MCPRemoteServerError.authorizationChanged
            }
            try requireRemoteAuthorization(authorization, serverID: server.id)
        } catch {
            // Retire only this observed connection, never a successor installed
            // while an older caller was waiting for its lifecycle task.
            if slots[server.id]?.phase == .running,
               slots[server.id]?.session === session {
                _ = beginStop(serverID: server.id)
            }
            throw error
        }
    }

    /// The transport asks for a fresh credential for every HTTP exchange. This
    /// wrapper keeps the original host provider authoritative and fences a token
    /// refresh that resumes after account, endpoint or session replacement.
    private func remoteAccessToken(
        for server: MCPServerDescriptor, resource: URL,
        authorization: MCPRemoteSessionAuthorization
    ) async throws -> String {
        try requireRemoteAuthorization(authorization, serverID: server.id)
        guard resource.absoluteString == authorization.configuration.resource.absoluteString else {
            throw MCPRemoteServerError.identityMismatch
        }
        let resolved = try await resolveRemoteBinding(
            for: server, expectedIdentity: authorization.identity
        )
        try requireRemoteAuthorization(authorization, serverID: server.id)
        guard resolved.revision == authorization.revision else {
            throw MCPRemoteServerError.authorizationChanged
        }
        let token: String
        do {
            token = try await resolved.binding.credentials.accessToken(for: resource)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw MCPRemoteServerError.requiresLinking
        }
        try Task.checkCancellation()
        let current = try await resolveRemoteBinding(
            for: server, expectedIdentity: authorization.identity
        )
        guard current.revision == authorization.revision else {
            throw MCPRemoteServerError.authorizationChanged
        }
        try requireRemoteAuthorization(authorization, serverID: server.id)
        if MCPRemoteToolConsentContext.isToolCallSubmission,
           MCPRemoteToolConsentContext.originalMCPServerID == server.id {
            guard let validate = MCPRemoteToolConsentContext.validateOriginalRemoteSubmission else {
                throw MCPRemoteServerError.authorizationChanged
            }
            // Refresh may outlive the user's remembered approval. Reuse its
            // original live grant/schema check after all resolver/token awaits.
            // The bound check finishes with the MainActor approval callback.
            try await validate()
            try Task.checkCancellation()
            try requireRemoteAuthorization(authorization, serverID: server.id)
            try requireScopedRemoteToolConsent(for: server)
        }
        return token
    }

    /// Suppress a completed response if its host account or current connection
    /// changed while the request was in flight. This never retries a tool call.
    private func validateRemoteResult(
        _ session: MCPClientSession, server: MCPServerDescriptor
    ) async throws {
        guard server.remoteConfiguration != nil else { return }
        guard let authorization = remoteAuthorizations[server.id],
              slots[server.id]?.phase == .running,
              slots[server.id]?.session === session else {
            throw MCPRemoteServerError.authorizationChanged
        }
        let resolved = try await resolveRemoteBinding(
            for: server, expectedIdentity: authorization.identity
        )
        try requireAcquiredRemoteSession(session, server: server, binding: resolved)
    }

    private func prepareServerForStart(
        _ descriptor: MCPServerDescriptor
    ) async throws -> (descriptor: MCPServerDescriptor, paths: MCPResolvedServerPaths) {
        let diagnostics = pathResolver.diagnostics(for: descriptor)
        await MCPTraceLogger.shared.log(
            "mcp_server_path_diagnostics",
            fields: diagnostics.logFields
        )
        do {
            var workingDescriptor = descriptor
            if workingDescriptor.packageName.lowercased().contains("server-filesystem"),
               workingDescriptor.arguments.isEmpty {
                let defaultAllowedDir = RuntimeFileLayout.default.clients.path
                try? FileManager.default.createDirectory(
                    atPath: defaultAllowedDir,
                    withIntermediateDirectories: true
                )
                workingDescriptor.arguments = [defaultAllowedDir]
                _ = try? await registry.upsert(workingDescriptor)
            }
            let paths = try pathResolver.resolve(workingDescriptor)
            let migrated = pathResolver.migratedDescriptor(workingDescriptor, paths: paths)
            if paths.requiredMigration {
                do {
                    _ = try await registry.upsert(migrated)
                } catch {
                    throw MCPServerPathResolutionError.migrationFailed(
                        error.localizedDescription
                    )
                }
                await MCPTraceLogger.shared.log("mcp_server_paths_migrated", fields: [
                    "serverID": descriptor.id.uuidString.lowercased(),
                    "packageName": descriptor.packageName,
                    "entryPointRelativePath": paths.entryPointRelativePath
                ])
            }
            return (migrated, paths)
        } catch {
            let classified = failure(for: error)
            await MCPTraceLogger.shared.log("mcp_server_path_resolution_failed", fields: [
                "serverID": descriptor.id.uuidString.lowercased(),
                "packageName": descriptor.packageName,
                "errorCode": classified.kind.rawValue,
                "message": classified.message
            ])
            throw error
        }
    }

    private func resolutionFailure(
        server: MCPServerDescriptor,
        error: Error
    ) -> MCPServerResolutionFailure {
        let classified = failure(for: safeRemoteError(error, for: server))
        return MCPServerResolutionFailure(
            serverID: server.id,
            packageName: server.packageName,
            displayName: server.displayName,
            errorCode: classified.kind.rawValue,
            message: classified.message
        )
    }

    private func failure(for error: Error) -> MCPServerFailure {
        if let remoteError = error as? MCPRemoteServerError {
            let kind: MCPServerFailureKind
            switch remoteError {
            case .connectionFailed: kind = .runtimeFailure
            default: kind = .missingConfiguration
            }
            return MCPServerFailure(kind: kind, message: remoteError.localizedDescription)
        }
        if let pathError = error as? MCPServerPathResolutionError {
            return MCPServerFailure(
                kind: pathError.failureKind,
                message: pathError.localizedDescription
            )
        }
        if let mcpError = error as? MCPError {
            switch mcpError {
            case .incompatiblePackage:
                return MCPServerFailure(
                    kind: .compatibilityFailure,
                    message: error.localizedDescription
                )
            case .secretUnavailable:
                return MCPServerFailure(
                    kind: .missingConfiguration,
                    message: error.localizedDescription
                )
            case .runtimeUnavailable:
                return MCPServerFailure(
                    kind: .nodeHostUnavailable,
                    message: error.localizedDescription
                )
            default:
                break
            }
        }
        return MCPServerFailure(
            kind: .runtimeFailure,
            message: error.localizedDescription
        )
    }
}

private struct MCPResolvedRemoteBinding: Sendable {
    let revision: UInt64
    let binding: MCPRemoteAuthorizationBinding
}

private struct MCPRemoteSessionAuthorization: Sendable {
    let generation: UInt64
    let revision: UInt64
    let intentRevision: UInt64
    let configuration: MCPRemoteServerConfiguration
    let identity: HanlinBridgeOAuthVerifiedIdentity

    static func sameIdentity(
        _ lhs: HanlinBridgeOAuthVerifiedIdentity, _ rhs: HanlinBridgeOAuthVerifiedIdentity
    ) -> Bool {
        lhs.issuer.absoluteString == rhs.issuer.absoluteString
            && lhs.subject == rhs.subject
            && lhs.resource.absoluteString == rhs.resource.absoluteString
    }
}

private struct MCPRuntimeRemoteCredentials: HanlinBridgeCredentialProvider {
    let token: @Sendable (URL) async throws -> String
    let revokeToken: @Sendable () async throws -> Void

    func accessToken(for resource: URL) async throws -> String {
        try await token(resource)
    }

    func revoke() async throws { try await revokeToken() }
}
