import Foundation

struct MCPServerRegistryDocument: Codable, Hashable, Sendable {
    static let currentSchemaVersion = 2

    var schemaVersion: Int
    var generation: UInt64
    var servers: [MCPServerDescriptor]
}

enum MCPServerRegistryError: LocalizedError, Sendable {
    case bothCopiesCorrupt(primary: String, backup: String)
    case unsupportedSchema(Int)
    case writeVerificationFailed(String)
    case environmentChanged

    var errorDescription: String? {
        switch self {
        case .bothCopiesCorrupt(let primary, let backup):
            "The MCP server registry and its backup are both unreadable. Primary: \(primary). Backup: \(backup)."
        case .unsupportedSchema(let version):
            "The MCP server registry uses unsupported schema version \(version)."
        case .writeVerificationFailed(let reason):
            "The MCP server registry could not be verified before saving: \(reason)."
        case .environmentChanged:
            "The saved MCP environment changed. Reload it before saving again."
        }
    }
}

actor MCPServerRegistryStore {
    private enum Candidate {
        case missing
        case valid(document: MCPServerRegistryDocument, data: Data)
        case corrupt(String)
        case unsupported(Int)
    }

    private let fileLayout: MCPFileLayout
    private let writeAtomically: @Sendable (Data, URL) throws -> Void

    init(
        fileLayout: MCPFileLayout = .default,
        writeAtomically: @escaping @Sendable (Data, URL) throws -> Void = { data, url in
            try data.write(to: url, options: .atomic)
        }
    ) {
        self.fileLayout = fileLayout
        self.writeAtomically = writeAtomically
    }

    func load() throws -> [MCPServerDescriptor] {
        try loadDocument(repairCopies: true).servers
    }

    @discardableResult
    func save(_ servers: [MCPServerDescriptor]) throws -> [MCPServerDescriptor] {
        try fileLayout.prepareIfNeeded()
        let current = try loadDocument(repairCopies: true)
        let sorted = servers.sorted { $0.id.uuidString < $1.id.uuidString }
        let document = MCPServerRegistryDocument(
            schemaVersion: MCPServerRegistryDocument.currentSchemaVersion,
            generation: current.generation &+ 1,
            servers: sorted
        )
        let data = try JSONEncoder.mcp.encode(document)
        let verified = try decodeDocument(data)
        guard try JSONEncoder.mcp.encode(verified) == data else {
            throw MCPServerRegistryError.writeVerificationFailed(
                "round-trip encoding was not stable"
            )
        }

        // The primary remains valid while the backup is replaced. Once the
        // backup is verified on disk, it protects the primary replacement.
        try writeAtomically(data, fileLayout.serverRegistryBackup)
        _ = try verifyCopy(at: fileLayout.serverRegistryBackup)
        try writeAtomically(data, fileLayout.serverRegistry)
        _ = try verifyCopy(at: fileLayout.serverRegistry)
        // Return the same representation that was committed. The existing ISO-8601
        // format normalizes Date precision, so callers must not publish pre-encode values.
        return verified.servers
    }

    func upsert(_ server: MCPServerDescriptor) throws -> [MCPServerDescriptor] {
        var servers = try load()
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            servers[index] = server
        } else {
            servers.append(server)
        }
        return try save(servers)
    }

    /// Apply original editable fields to the actual current registry row.
    /// Environment references and installed package identity are never accepted
    /// from a stale UI/host settings snapshot.
    func updateSettings(for id: UUID, settings: MCPServerSettings) throws -> [MCPServerDescriptor] {
        var servers = try load()
        guard let index = servers.firstIndex(where: { $0.id == id }) else {
            throw MCPError.serverNotFound
        }
        try settings.apply(to: &servers[index])
        return try save(servers)
    }

    /// Remote rows use the same registry and generation transaction. A stale
    /// endpoint editor cannot restore an earlier resource/account boundary.
    func updateRemoteSettings(
        for id: UUID, settings: MCPRemoteServerSettings
    ) throws -> [MCPServerDescriptor] {
        var servers = try load()
        guard let index = servers.firstIndex(where: { $0.id == id }) else {
            throw MCPError.serverNotFound
        }
        try settings.apply(to: &servers[index])
        return try save(servers)
    }

    /// Commit only the edited environment, preserving newer descriptor metadata.
    /// The expected environment is checked without suspending this actor.
    func replaceEnvironment(
        for id: UUID,
        matching expected: [MCPEnvironmentVariable],
        with environment: [MCPEnvironmentVariable]
    ) throws -> [MCPServerDescriptor] {
        var servers = try load()
        guard let index = servers.firstIndex(where: { $0.id == id }),
              servers[index].environment == expected else {
            throw MCPServerRegistryError.environmentChanged
        }
        guard servers[index].remoteConfiguration == nil else {
            throw MCPRemoteServerError.installedPackageRequired
        }
        servers[index].environment = environment
        servers[index].updatedAt = .now
        return try save(servers)
    }

    /// Read both persisted generations without repair. A backup can already
    /// contain the new references when replacement of the primary fails.
    func retainedSecretReferences() throws -> Set<String> {
        var references: Set<String> = []
        for candidate in [
            readCandidate(at: fileLayout.serverRegistry),
            readCandidate(at: fileLayout.serverRegistryBackup)
        ] {
            switch candidate {
            case .valid(let document, _):
                references.formUnion(document.servers.flatMap(\.environment).compactMap(\.secretReference))
            case .missing:
                break
            case .unsupported(let version):
                throw MCPServerRegistryError.unsupportedSchema(version)
            case .corrupt:
                throw MCPServerRegistryError.writeVerificationFailed("persisted secret references are unreadable")
            }
        }
        return references
    }

    /// A stale remote administration request cannot delete an installed row.
    func removeRemote(id: UUID) throws -> [MCPServerDescriptor] {
        var servers = try load()
        guard let index = servers.firstIndex(where: { $0.id == id }) else {
            throw MCPError.serverNotFound
        }
        guard servers[index].remoteConfiguration != nil else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        servers.remove(at: index)
        return try save(servers)
    }

    func remove(id: UUID) throws -> [MCPServerDescriptor] {
        var servers = try load()
        servers.removeAll { $0.id == id }
        return try save(servers)
    }

    private func loadDocument(repairCopies: Bool) throws -> MCPServerRegistryDocument {
        try fileLayout.prepareIfNeeded()
        let primary = readCandidate(at: fileLayout.serverRegistry)
        let backup = readCandidate(at: fileLayout.serverRegistryBackup)

        // A future schema is not corruption. Never "repair" it from an older
        // readable copy, including after an interrupted newer writer's save.
        switch (primary, backup) {
        case (.unsupported(let version), _), (_, .unsupported(let version)):
            throw MCPServerRegistryError.unsupportedSchema(version)
        case (.missing, .missing):
            return MCPServerRegistryDocument(
                schemaVersion: MCPServerRegistryDocument.currentSchemaVersion,
                generation: 0,
                servers: []
            )
        case (.corrupt(let primaryError), .corrupt(let backupError)):
            throw MCPServerRegistryError.bothCopiesCorrupt(
                primary: primaryError,
                backup: backupError
            )
        default:
            break
        }

        let selected: (document: MCPServerRegistryDocument, data: Data)
        switch (primary, backup) {
        case (.valid(let primaryDocument, let primaryData), .valid(let backupDocument, let backupData)):
            selected = primaryDocument.generation >= backupDocument.generation
                ? (primaryDocument, primaryData)
                : (backupDocument, backupData)
        case (.valid(let document, let data), _), (_, .valid(let document, let data)):
            selected = (document, data)
        case (.corrupt(let error), .missing):
            throw MCPServerRegistryError.bothCopiesCorrupt(
                primary: error,
                backup: "copy is missing"
            )
        case (.missing, .corrupt(let error)):
            throw MCPServerRegistryError.bothCopiesCorrupt(
                primary: "copy is missing",
                backup: error
            )
        case (.unsupported(let version), _), (_, .unsupported(let version)):
            throw MCPServerRegistryError.unsupportedSchema(version)
        case (.missing, .missing), (.corrupt, .corrupt):
            preconditionFailure("Handled above")
        }

        if repairCopies {
            try repairCopy(fileLayout.serverRegistry, candidate: primary, with: selected.data)
            try repairCopy(fileLayout.serverRegistryBackup, candidate: backup, with: selected.data)
        }
        return selected.document
    }

    private func readCandidate(at url: URL) -> Candidate {
        do {
            let data = try Data(contentsOf: url)
            return .valid(document: try decodeDocument(data), data: data)
        } catch MCPServerRegistryError.unsupportedSchema(let version) {
            return .unsupported(version)
        } catch {
            // fileExists can return false when directory traversal is denied.
            // Only a proved missing file is empty; every other failure is unknown.
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain,
               failure.code == NSFileReadNoSuchFileError || failure.code == NSFileNoSuchFileError {
                return .missing
            }
            return .corrupt(sanitizedDiagnostic(error))
        }
    }

    private func decodeDocument(_ data: Data) throws -> MCPServerRegistryDocument {
        struct Header: Decodable { let schemaVersion: Int }
        if let header = try? JSONDecoder.mcp.decode(Header.self, from: data) {
            guard header.schemaVersion == 1
                    || header.schemaVersion == MCPServerRegistryDocument.currentSchemaVersion else {
                throw MCPServerRegistryError.unsupportedSchema(header.schemaVersion)
            }
            let document = try JSONDecoder.mcp.decode(MCPServerRegistryDocument.self, from: data)
            if document.schemaVersion == 1,
               document.servers.contains(where: { $0.remoteConfiguration != nil }) {
                throw MCPServerRegistryError.writeVerificationFailed(
                    "Remote MCP records require registry schema version 2."
                )
            }
            try verifyUniqueServerIDs(document.servers)
            return document
        }
        let legacy = try JSONDecoder.mcp.decode([MCPServerDescriptor].self, from: data)
        guard legacy.allSatisfy({ $0.remoteConfiguration == nil }) else {
            throw MCPServerRegistryError.writeVerificationFailed(
                "Legacy MCP arrays cannot contain remote resources."
            )
        }
        try verifyUniqueServerIDs(legacy)
        return MCPServerRegistryDocument(schemaVersion: 0, generation: 0, servers: legacy)
    }

    private func verifyUniqueServerIDs(_ servers: [MCPServerDescriptor]) throws {
        guard Set(servers.map(\.id)).count == servers.count else {
            throw MCPServerRegistryError.writeVerificationFailed("Duplicate MCP server identifiers.")
        }
    }

    private func repairCopy(_ url: URL, candidate: Candidate, with data: Data) throws {
        if case .valid(let document, _) = candidate,
           let selected = try? decodeDocument(data),
           document == selected {
            return
        }
        try data.write(to: url, options: .atomic)
        _ = try verifyCopy(at: url)
    }

    private func verifyCopy(at url: URL) throws -> MCPServerRegistryDocument {
        do {
            return try decodeDocument(Data(contentsOf: url))
        } catch {
            throw MCPServerRegistryError.writeVerificationFailed(sanitizedDiagnostic(error))
        }
    }

    private func sanitizedDiagnostic(_ error: Error) -> String {
        String(describing: error)
            .replacingOccurrences(
                of: #"(?i)(token|secret|password|api[_-]?key)\s*[:=]\s*[^\s,;]+"#,
                with: "$1=<redacted>",
                options: .regularExpression
            )
    }
}
