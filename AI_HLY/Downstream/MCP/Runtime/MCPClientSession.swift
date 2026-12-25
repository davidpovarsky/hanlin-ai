import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinAgentCore
import MCP

struct MCPToolCallOutput: Sendable {
    var content: [Tool.Content]
    var isError: Bool
    var structuredContent: Value? = nil
}

actor MCPClientSession {
    enum ToolListError: LocalizedError, Equatable {
        case repeatedCursor(String)

        var errorDescription: String? {
            switch self {
            case .repeatedCursor(let cursor):
                return "The MCP server repeated a tools/list cursor: " + cursor
            }
        }
    }

    nonisolated let toolListChanges: AsyncStream<Void>

    let server: MCPServerDescriptor
    private let client: Client
    private let transport: any MCPManagedTransport
    private let toolListChangeContinuation: AsyncStream<Void>.Continuation
    private(set) var tools: [MCPToolDescriptor] = []
    var declaredServerArtwork: HanlinToolIconSet? {
        MCPToolDescriptor.presentationIcons(tool: nil, server: serverIcons)
    }

    private var serverIcons: [MCP.Icon]?
    private var serverCapabilities: MCP.Server.Capabilities?
    private var disconnectTask: Task<Void, Never>?
    private var toolLoadTask: Task<[MCPToolDescriptor], Error>?
    private var toolLoadInvalidated = false
    private var disconnected = false

    init(server: MCPServerDescriptor, transport: any MCPManagedTransport) {
        self.server = server
        self.transport = transport
        var continuation: AsyncStream<Void>.Continuation!
        toolListChanges = AsyncStream { continuation = $0 }
        toolListChangeContinuation = continuation
        client = Client(
            name: "Hanlin",
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1",
            title: "\(HanlinHostNames.current.assistant) MCP Client"
        )
    }

    func connect() async throws -> [MCPToolDescriptor] {
        await client.onNotification(ToolListChangedNotification.self) { [weak self] _ in
            await self?.invalidateTools()
        }
        let initialization = try await client.connect(transport: transport)
        try await transport.didNegotiateProtocolVersion(initialization.protocolVersion)
        serverIcons = initialization.serverInfo.icons.map { Array($0.prefix(8)) }
        serverCapabilities = initialization.capabilities
        return try await loadTools()
    }

    func refreshTools() async throws -> [MCPToolDescriptor] {
        return try await loadTools()
    }


    /// The declaration returned by this original connection's initialize result.
    /// It describes the server, not which optional client features Hanlin exposes.
    func capabilities() throws -> MCP.Server.Capabilities {
        guard !disconnected, disconnectTask == nil, let serverCapabilities else {
            throw MCP.MCPError.methodNotFound("Server capabilities not initialized")
        }
        return serverCapabilities
    }

    func resources(cursor: String?) async throws -> MCP.ListResources.Result {
        try requireContentCapability(\.resources, "Resources")
        let parameters = cursor.map { ListResources.Parameters(cursor: $0) } ?? .init()
        return try await cancellableRequest(ListResources.request(parameters))
    }

    func resourceTemplates(cursor: String?) async throws -> MCP.ListResourceTemplates.Result {
        try requireContentCapability(\.resources, "Resources")
        let parameters = cursor.map { ListResourceTemplates.Parameters(cursor: $0) } ?? .init()
        return try await cancellableRequest(ListResourceTemplates.request(parameters))
    }

    func readResource(uri: String) async throws -> MCP.ReadResource.Result {
        try requireContentCapability(\.resources, "Resources")
        return try await cancellableRequest(ReadResource.request(.init(uri: uri)))
    }

    func prompts(cursor: String?) async throws -> MCP.ListPrompts.Result {
        try requireContentCapability(\.prompts, "Prompts")
        let parameters = cursor.map { ListPrompts.Parameters(cursor: $0) } ?? .init()
        return try await cancellableRequest(ListPrompts.request(parameters))
    }

    func prompt(name: String, arguments: [String: String]?) async throws -> MCP.GetPrompt.Result {
        try requireContentCapability(\.prompts, "Prompts")
        return try await cancellableRequest(GetPrompt.request(.init(name: name, arguments: arguments)))
    }

    private func requireContentCapability<T>(
        _ keyPath: KeyPath<MCP.Server.Capabilities, T?>, _ name: String
    ) throws {
        guard try capabilities()[keyPath: keyPath] != nil else {
            throw MCP.MCPError.methodNotFound("\(name) is not supported by the server")
        }
    }

    /// Keep the complete pinned SDK result and join the original context even
    /// when cancellation arrives before its nested registration task executes.
    private func cancellableRequest<M: MCP.Method>(_ request: Request<M>) async throws -> M.Result {
        let owner = RuntimeUserOperation.current
        let ticket = MCPRequestCancellation(requestID: request.id, client: client, transport: transport)
        return try await withTaskCancellationHandler {
            let interruption = owner?.registerInterruption { ticket.cancel(reason: $0) }
            defer { if let interruption { owner?.unregisterInterruption(interruption) } }
            var contextCreated = false
            do {
                try owner?.checkInterruption()
                try Task.checkCancellation()
                try await transport.armRequest(ticket)
                try owner?.checkInterruption()
                try Task.checkCancellation()
                let context = try await client.send(request)
                contextCreated = true
                // No early throw here: a returned context can still be awaiting
                // registration inside the SDK. The armed ticket settles that path.
                let result = try await context.value
                await transport.finishRequest(ticket, contextCreated: true)
                try owner?.checkInterruption()
                try Task.checkCancellation()
                guard !disconnected, disconnectTask == nil else { throw CancellationError() }
                return result
            } catch {
                await transport.finishRequest(ticket, contextCreated: contextCreated)
                try owner?.checkInterruption()
                try Task.checkCancellation()
                throw error
            }
        } onCancel: {
            ticket.cancel(reason: owner?.snapshot.reason ?? "The owning operation was cancelled.")
        }
    }

    /// The wire SDK has its own numeric projection. Display DTO admission never
    /// authorizes rounding the actual remote operation input.
    nonisolated static func checkedArguments(_ argumentsJSON: String) throws -> [String: Value]? {
        if argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        let data = Data(argumentsJSON.utf8)
        guard case .object(let object) = try JSONDecoder().decode(Value.self, from: data) else {
            throw MCPError.invalidPackageSpec
        }
        try HanlinHostSchemaValidation.requireSameMCPWireValue(
            originalJSON: data, projectedJSON: JSONEncoder().encode(object)
        )
        return object
    }

    func call(name: String, argumentsJSON: String) async throws -> MCPToolCallOutput {
        try await call(name: name, argumentsJSON: argumentsJSON,
            expectedDescriptor: nil, beforeDispatch: nil)
    }

    func call(name: String, argumentsJSON: String,
              expectedDescriptor: MCPToolDescriptor? = nil,
              beforeDispatch: (@Sendable () async throws -> Void)? = nil) async throws -> MCPToolCallOutput {
        let arguments = try Self.checkedArguments(argumentsJSON)
        // Match the pinned callTool convenience's optional strict capability
        // check, parameters and nil metadata while knowing the original ID
        // before its asynchronous pending-request registration begins.
        if await client.configuration.strict {
            guard let serverCapabilities else {
                throw MCP.MCPError.methodNotFound("Server capabilities not initialized")
            }
            guard serverCapabilities.tools != nil else {
                throw MCP.MCPError.methodNotFound("Tools is not supported by the server")
            }
        }
        let owner = RuntimeUserOperation.current
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard !disconnected, disconnectTask == nil else { throw CancellationError() }
        if let expectedDescriptor, !containsOriginalDescriptor(expectedDescriptor, named: name) {
            throw MCPError.toolNotFound
        }
        try await beforeDispatch?()
        try owner?.checkInterruption()
        try Task.checkCancellation()
        guard !disconnected, disconnectTask == nil else { throw CancellationError() }
        if let expectedDescriptor, !containsOriginalDescriptor(expectedDescriptor, named: name) {
            throw MCPError.toolNotFound
        }
        let request = CallTool.request(.init(name: name, arguments: arguments, meta: nil))
        let response = try await cancellableRequest(request)
        return MCPToolCallOutput(content: response.content, isError: response.isError ?? false,
                                 structuredContent: response.structuredContent)
    }

    /// The original catalog alone owns alias collision suffixes. Compare every
    /// original session field and requested raw name, excluding only that alias.
    private func containsOriginalDescriptor(_ expected: MCPToolDescriptor, named name: String) -> Bool {
        guard expected.serverID == server.id, expected.originalName == name else { return false }
        return tools.contains { original in
            var registered = original
            registered.exposedName = expected.exposedName
            return registered == expected
        }
    }

    func disconnect() async {
        if let disconnectTask {
            await disconnectTask.value
            return
        }
        guard !disconnected else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            // The pinned MCP Swift SDK's Client.disconnect() owns transport
            // disconnection; calling transport.disconnect() here as well would
            // duplicate the host stop request.
            await self.client.disconnect()
            await self.finishDisconnect()
        }
        disconnectTask = task
        await task.value
    }

    private func loadTools() async throws -> [MCPToolDescriptor] {
        // Actor reentrancy allows refresh notifications and explicit refreshes to
        // overlap. Share one complete observation so pages cannot clear each other.
        try Task.checkCancellation()
        // A valid MCP server may expose only resources/prompts, or neither.
        // Do not probe an unadvertised tools endpoint during startup/refresh.
        guard try capabilities().tools != nil else {
            tools = []
            return []
        }
        if let toolLoadTask {
            let result = try await toolLoadTask.value
            try Task.checkCancellation()
            return result
        }
        let task = Task { try await self.loadCurrentTools() }
        toolLoadTask = task
        let result = try await task.value
        try Task.checkCancellation()
        return result
    }

    private func invalidateTools() {
        toolLoadInvalidated = true
        toolListChangeContinuation.yield()
    }

    private func loadCurrentTools() async throws -> [MCPToolDescriptor] {
        // Clear the shared task before it completes, rather than in an awaiting
        // caller. A later notification must never join an already-stale result.
        defer { toolLoadTask = nil }
        while true {
            try Task.checkCancellation()
            toolLoadInvalidated = false
            let result: [MCPToolDescriptor]
            do {
                result = try await performLoadTools()
            } catch {
                // Preserve the original failure. If its notification observer
                // joined this failed read, leave one refresh event after it drains.
                if toolLoadInvalidated { toolListChangeContinuation.yield() }
                throw error
            }
            if toolLoadInvalidated { continue }
            // Commit within this task so an older waiter cannot overwrite a newer
            // catalog after actor reentrancy has admitted another refresh.
            tools = result
            return result
        }
    }

    private func performLoadTools() async throws -> [MCPToolDescriptor] {
        await transport.beginSchemaObservation()
        let result: [Tool]
        let originalSchemas: [String: Data]
        do {
            var listed: [Tool] = []
            var cursor: String?
            var seenCursors: Set<Data> = []
            repeat {
                let page = try await client.listTools(cursor: cursor)
                listed.append(contentsOf: page.tools)
                cursor = page.nextCursor
                if let cursor, !seenCursors.insert(Data(cursor.utf8)).inserted {
                    throw ToolListError.repeatedCursor(cursor)
                }
            } while cursor != nil
            originalSchemas = try await transport.finishSchemaObservation()
            result = listed
        } catch {
            // This also clears pending request IDs after SDK/transport failures.
            // Cleanup cannot replace the original request or schema error.
            await transport.discardSchemaObservation()
            throw error
        }

        var descriptors: [MCPToolDescriptor] = []
        for tool in result {
            let exposed = MCPToolNameCodec.exposedName(
                serverSlug: server.slug,
                toolName: tool.name,
                discriminator: "\(server.id.uuidString):\(tool.name)"
            )
            guard let originalSchema = originalSchemas[Data(tool.name.utf8).base64EncodedString()] else {
                throw HanlinHostSchemaValidation.Failure.invalidArguments
            }
            // Read declared annotations/_meta, without interpreting tool names as policy.
            let encodedTool = try JSONSerialization.jsonObject(with: JSONEncoder().encode(tool)) as? [String: Any]
            let annotations = encodedTool?["annotations"] as? [String: Any]
            let metadata = ((encodedTool?["_meta"] as? [String: Any])?["hanlin"] as? [String: Any]) ?? [:]
            let executionPresentation: HanlinToolExecutionPresentationDescriptor?
            if let value = metadata["executionPresentation"] as? [String: Any],
               let bytes = try? JSONSerialization.data(withJSONObject: value) {
                executionPresentation = try? JSONDecoder().decode(HanlinToolExecutionPresentationDescriptor.self, from: bytes)
            } else { executionPresentation = nil }
            descriptors.append(MCPToolDescriptor(
                serverID: server.id,
                serverSlug: server.slug,
                serverDisplayName: server.displayName,
                originalName: tool.name,
                exposedName: exposed,
                title: tool.title,
                summary: tool.description,
                inputSchemaJSON: originalSchema,
                originalInputSchemaVerified: true,
                readOnlyHint: annotations?["readOnlyHint"] as? Bool,
                destructiveHint: annotations?["destructiveHint"] as? Bool,
                requiresApproval: metadata["requiresApproval"] as? Bool,
                executionPresentation: executionPresentation,
                presentationIcons: MCPToolDescriptor.presentationIcons(tool: tool.icons, server: serverIcons)
            ))
        }
        return descriptors
    }

    private func finishDisconnect() {
        disconnected = true
        disconnectTask = nil
        toolListChangeContinuation.finish()
    }
}
