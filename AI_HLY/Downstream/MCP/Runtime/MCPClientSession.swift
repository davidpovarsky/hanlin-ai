import Foundation
import HanlinPlatformContracts
import HanlinAgentCore
import MCP

struct MCPToolCallOutput: Sendable {
    var content: [Tool.Content]
    var isError: Bool
    var structuredContent: Value? = nil
}

actor MCPClientSession {
    nonisolated let toolListChanges: AsyncStream<Void>

    let server: MCPServerDescriptor
    private let client: Client
    private let transport: EmbeddedNodeMCPTransport
    private let toolListChangeContinuation: AsyncStream<Void>.Continuation
    private(set) var tools: [MCPToolDescriptor] = []
    private var serverIcons: [MCP.Icon]?
    private var disconnectTask: Task<Void, Never>?
    private var toolLoadTask: Task<[MCPToolDescriptor], Error>?
    private var disconnected = false

    init(server: MCPServerDescriptor, transport: EmbeddedNodeMCPTransport) {
        self.server = server
        self.transport = transport
        var continuation: AsyncStream<Void>.Continuation!
        toolListChanges = AsyncStream { continuation = $0 }
        toolListChangeContinuation = continuation
        client = Client(
            name: "Hanlin",
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1",
            title: "Hanlin MCP Client"
        )
    }

    func connect() async throws -> [MCPToolDescriptor] {
        await client.onNotification(ToolListChangedNotification.self) { [toolListChangeContinuation] _ in
            toolListChangeContinuation.yield()
        }
        let initialization = try await client.connect(transport: transport)
        serverIcons = initialization.serverInfo.icons.map { Array($0.prefix(8)) }
        tools = try await loadTools()
        return tools
    }

    func refreshTools() async throws -> [MCPToolDescriptor] {
        tools = try await loadTools()
        return tools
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
        let arguments = try Self.checkedArguments(argumentsJSON)
        // The pinned SDK's async convenience returns a tuple that discards
        // structuredContent. Its public RequestContext preserves the full result.
        let owner = RuntimeUserOperation.current
        try owner?.checkInterruption()
        try Task.checkCancellation()
        let context: RequestContext<CallTool.Result> = try await client.callTool(name: name, arguments: arguments)
        let client = client
        let interruption = owner?.registerInterruption { reason in
            Task.detached { try? await client.cancelRequest(context.requestID, reason: reason) }
        }
        defer { if let interruption { owner?.unregisterInterruption(interruption) } }
        let response = try await withTaskCancellationHandler {
            try owner?.checkInterruption()
            try Task.checkCancellation()
            let value = try await context.value
            try owner?.checkInterruption()
            try Task.checkCancellation()
            return value
        } onCancel: {
            Task.detached { try? await client.cancelRequest(context.requestID, reason: "The owning operation was cancelled.") }
        }
        return MCPToolCallOutput(content: response.content, isError: response.isError ?? false,
                                 structuredContent: response.structuredContent)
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
        if let toolLoadTask {
            let result = try await toolLoadTask.value
            try Task.checkCancellation()
            return result
        }
        let task = Task { try await self.performLoadTools() }
        toolLoadTask = task
        defer { toolLoadTask = nil }
        let result = try await task.value
        try Task.checkCancellation()
        return result
    }

    private func performLoadTools() async throws -> [MCPToolDescriptor] {
        await transport.beginSchemaObservation()
        var result: [Tool] = []
        var cursor: String?
        repeat {
            let page = try await client.listTools(cursor: cursor)
            result.append(contentsOf: page.tools)
            cursor = page.nextCursor
        } while cursor != nil

        let originalSchemas = try await transport.finishSchemaObservation()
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
