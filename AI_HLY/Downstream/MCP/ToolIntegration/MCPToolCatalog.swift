import Foundation

actor MCPToolCatalog {
    private var descriptorsByName: [String: MCPToolDescriptor] = [:]
    // A late cross-actor publication or cleanup may arrive after a successor.
    // Keep these tombstones after forget; server UUID reuse must not revive it.
    private var remoteRevisions: [UUID: UInt64] = [:]

    func replace(
        server: MCPServerDescriptor, tools: [MCPToolDescriptor], remoteRevision: UInt64?
    ) -> [MCPToolDescriptor] {
        guard admitRemoteRevision(remoteRevision, serverID: server.id) else { return [] }
        return replace(server: server, tools: tools)
    }

    func remove(serverID: UUID, remoteRevision: UInt64?) {
        guard admitRemoteRevision(remoteRevision, serverID: serverID) else { return }
        remove(serverID: serverID)
    }

    func forget(serverID: UUID, remoteRevision: UInt64?) {
        remove(serverID: serverID, remoteRevision: remoteRevision)
    }

    private func admitRemoteRevision(_ revision: UInt64?, serverID: UUID) -> Bool {
        guard let revision else { return true }
        guard revision > remoteRevisions[serverID, default: 0] else { return false }
        remoteRevisions[serverID] = revision
        return true
    }

    func replace(server: MCPServerDescriptor, tools: [MCPToolDescriptor]) -> [MCPToolDescriptor] {
        descriptorsByName = descriptorsByName.filter { $0.value.serverID != server.id }
        var registered: [MCPToolDescriptor] = []
        for var tool in tools.sorted(by: { $0.originalName < $1.originalName }) {
            let discriminator = "\(server.id.uuidString):\(tool.originalName)"
            if let existing = descriptorsByName[tool.exposedName],
               existing.serverID != server.id || existing.originalName != tool.originalName {
                tool.exposedName = MCPToolNameCodec.collisionName(tool.exposedName, discriminator: discriminator)
            }
            descriptorsByName[tool.exposedName] = tool
            registered.append(tool)
        }
        return registered
    }

    func remove(serverID: UUID) {
        descriptorsByName = descriptorsByName.filter { $0.value.serverID != serverID }
    }

    func forget(serverID: UUID) {
        remove(serverID: serverID)
    }

    func liveDescriptor(serverID: UUID, toolName: String) -> MCPToolDescriptor? {
        descriptorsByName.values.first {
            $0.serverID == serverID && $0.originalName == toolName
        }
    }

    func descriptors(serverIDs: Set<UUID>) -> [MCPToolDescriptor] {
        descriptorsByName.values
            .filter { serverIDs.contains($0.serverID) }
            .sorted { $0.exposedName < $1.exposedName }
    }
}
