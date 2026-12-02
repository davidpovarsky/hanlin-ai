import Foundation
import Testing
@testable import AI_Hanlin

struct MCPRemoteCatalogOrderingTests {
    @Test
    func newerRemovalRejectsDelayedReplacementAndForgetRetainsItsTombstone() async throws {
        let catalog = MCPToolCatalog()
        let server = try remoteServer(name: "Remote catalog")
        let oldTool = tool(server: server, name: "old_read")
        let successorTool = tool(server: server, name: "successor_read")

        _ = await catalog.replace(server: server, tools: [oldTool], remoteRevision: 1)
        await catalog.remove(serverID: server.id, remoteRevision: 3)

        // Model a publication already queued by the retired connection, arriving
        // after its newer cleanup. It cannot make the old authority live again.
        let delayed = await catalog.replace(
            server: server, tools: [oldTool], remoteRevision: 2
        )
        let removed = await catalog.descriptors(serverIDs: [server.id])
        #expect(delayed.isEmpty)
        #expect(removed.isEmpty)

        await catalog.forget(serverID: server.id, remoteRevision: 4)
        let beforeForget = await catalog.replace(
            server: server, tools: [oldTool], remoteRevision: 3
        )
        let equalToForget = await catalog.replace(
            server: server, tools: [oldTool], remoteRevision: 4
        )
        let forgotten = await catalog.liveDescriptor(serverID: server.id, toolName: oldTool.originalName)
        #expect(beforeForget.isEmpty)
        #expect(equalToForget.isEmpty)
        #expect(forgotten == nil)

        // The retained tombstone must still permit a genuinely newer connection
        // with the same server UUID to publish its own original descriptors.
        let accepted = await catalog.replace(
            server: server, tools: [successorTool], remoteRevision: 5
        )
        let current = await catalog.descriptors(serverIDs: [server.id])
        #expect(accepted == [successorTool])
        #expect(current == [successorTool])
    }

    @Test
    func newerReplacementSurvivesDelayedRemovalAndUnrelatedServerRevisions() async throws {
        let catalog = MCPToolCatalog()
        let server = try remoteServer(name: "Successor catalog")
        let otherServer = try remoteServer(name: "Independent catalog")
        let oldTool = tool(server: server, name: "old_read")
        let successorTool = tool(server: server, name: "successor_read")
        let independentTool = tool(server: otherServer, name: "independent_read")

        _ = await catalog.replace(server: server, tools: [oldTool], remoteRevision: 1)
        let accepted = await catalog.replace(
            server: server, tools: [successorTool], remoteRevision: 3
        )
        let independent = await catalog.replace(
            server: otherServer, tools: [independentTool], remoteRevision: 1
        )

        // A delayed cleanup from the old connection must not delete the newer
        // connection, including a duplicate operation at its accepted revision.
        await catalog.remove(serverID: server.id, remoteRevision: 2)
        await catalog.forget(serverID: server.id, remoteRevision: 2)
        await catalog.remove(serverID: server.id, remoteRevision: 3)
        let surviving = await catalog.descriptors(serverIDs: [server.id])
        let old = await catalog.liveDescriptor(serverID: server.id, toolName: oldTool.originalName)
        #expect(accepted == [successorTool])
        #expect(surviving == [successorTool])
        #expect(old == nil)
        #expect(independent == [independentTool])

        await catalog.remove(serverID: server.id, remoteRevision: 4)
        let removed = await catalog.descriptors(serverIDs: [server.id])
        let unaffected = await catalog.descriptors(serverIDs: [otherServer.id])
        #expect(removed.isEmpty)
        #expect(unaffected == [independentTool])
    }

    private func remoteServer(name: String) throws -> MCPServerDescriptor {
        let configuration = try MCPRemoteServerConfiguration(
            origin: URL(string: "https://gateway.example.invalid")!,
            resource: URL(string: "https://gateway.example.invalid/mcp")!
        )
        return try MCPServerDescriptor(remoteConfiguration: configuration, displayName: name)
    }

    private func tool(server: MCPServerDescriptor, name: String) -> MCPToolDescriptor {
        MCPToolDescriptor(
            serverID: server.id,
            serverSlug: server.slug,
            serverDisplayName: server.displayName,
            originalName: name,
            exposedName: "remote_\(server.id.uuidString.replacingOccurrences(of: "-", with: ""))_\(name)",
            title: nil,
            summary: nil,
            inputSchemaJSON: Data(#"{"type":"object","properties":{}}"#.utf8)
        )
    }
}
