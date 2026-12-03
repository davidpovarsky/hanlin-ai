import Foundation
import HanlinLocalization

/// Public routing metadata only. OAuth credentials and client secrets never
/// belong in a descriptor, the registry, or an environment-variable editor.
public struct MCPRemoteServerConfiguration: Codable, Hashable, Sendable {
    public let origin: URL
    public let resource: URL
    public var endpoint: URL { resource }

    public init(origin: URL, resource: URL) throws {
        try Self.validateHTTPS(origin)
        try Self.validateHTTPS(resource)
        guard origin.path.isEmpty || origin.path == "/",
              origin.host?.lowercased() == resource.host?.lowercased(),
              (origin.port ?? 443) == (resource.port ?? 443) else {
            throw MCPRemoteServerError.invalidOrigin
        }
        self.origin = origin
        self.resource = resource
    }

    private enum CodingKeys: String, CodingKey { case origin, resource }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            origin: values.decode(URL.self, forKey: .origin),
            resource: values.decode(URL.self, forKey: .resource)
        )
    }

    static func validateHTTPS(_ url: URL) throws {
        guard url.baseURL == nil, url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              url.absoluteString.utf8.count <= 4_096,
              url.port.map({ (1...65_535).contains($0) }) ?? true,
              !url.absoluteString.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0)
              }) else {
            throw MCPRemoteServerError.invalidEndpoint
        }
    }
}

public enum MCPServerTransportKind: String, Codable, Hashable, Sendable {
    case embeddedNode
    case remoteHTTPS
}

/// Editable remote metadata, with the original resource retained for an atomic
/// stale-editor check. It cannot change an installed package into a remote row.
public struct MCPRemoteServerSettings: Hashable, Sendable {
    let serverID: UUID
    let expectedConfiguration: MCPRemoteServerConfiguration

    public var configuration: MCPRemoteServerConfiguration
    public var displayName: String
    public var isGloballyEnabled: Bool
    public var isEnabledForNewChats: Bool
    public var autoStart: Bool

    public init(server: MCPServerDescriptor) throws {
        guard let configuration = server.remoteConfiguration else {
            throw MCPRemoteServerError.remoteServerRequired
        }
        serverID = server.id
        expectedConfiguration = configuration
        self.configuration = configuration
        displayName = server.displayName
        isGloballyEnabled = server.isGloballyEnabled
        isEnabledForNewChats = server.isEnabledForNewChats
        autoStart = server.autoStart
    }

    func apply(to server: inout MCPServerDescriptor) throws {
        guard server.id == serverID,
              server.remoteConfiguration == expectedConfiguration else {
            throw MCPRemoteServerError.configurationChanged
        }
        server.displayName = try Self.validateDisplayName(displayName)
        server.remoteConfiguration = configuration
        server.isGloballyEnabled = isGloballyEnabled
        server.isEnabledForNewChats = isEnabledForNewChats
        server.autoStart = autoStart
        if configuration != expectedConfiguration { server.cachedToolCount = 0 }
        server.updatedAt = .now
    }

    static func validateDisplayName(_ value: String) throws -> String {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= 512,
              !name.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0)
              }) else {
            throw MCPRemoteServerError.invalidDisplayName
        }
        return name
    }
}

public enum MCPRemoteServerError: LocalizedError, Sendable {
    case invalidEndpoint
    case invalidOrigin
    case invalidDisplayName
    case remoteServerRequired
    case installedPackageRequired
    case configurationChanged
    case requiresLinking
    case identityMismatch
    case authorizationChanged
    case connectionFailed
    case operationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            MCPL10n.string("Enter an absolute HTTPS endpoint without credentials, a query, or a fragment.")
        case .invalidOrigin:
            MCPL10n.string("The HTTPS origin must contain only the host and port and must match the resource endpoint.")
        case .invalidDisplayName:
            MCPL10n.string("Enter a server name of up to 512 bytes without control characters.")
        case .remoteServerRequired:
            MCPL10n.string("This action requires a remote HTTPS MCP server.")
        case .installedPackageRequired:
            MCPL10n.string("This action requires an installed JavaScript MCP package.")
        case .configurationChanged:
            MCPL10n.string("The remote server changed. Reload its settings before continuing.")
        case .requiresLinking:
            MCPL10n.string("Account linking is unavailable until the host configures a trusted identity provider.")
        case .identityMismatch:
            MCPL10n.string("The verified account does not match this MCP resource.")
        case .connectionFailed:
            MCPL10n.string("The remote MCP connection could not be established.")
        case .operationFailed:
            MCPL10n.string("The remote MCP operation could not be completed.")
        case .authorizationChanged:
            MCPL10n.string("The account or authorization configuration changed. Connect again.")
        }
    }
}
