import Foundation

public struct MCPEnvironmentVariable: Codable, Hashable, Sendable, Identifiable {
    public var id: String { name }
    public internal(set) var name: String
    public internal(set) var value: String?
    public internal(set) var secretReference: String?
    public internal(set) var isEnabled: Bool
    public internal(set) var note: String?
    public internal(set) var tags: [String]

    public var isSecret: Bool { secretReference != nil }

    public init(
        name: String,
        value: String? = nil,
        secretReference: String? = nil,
        isEnabled: Bool = true,
        note: String? = nil,
        tags: [String] = []
    ) {
        self.name = name
        self.value = value
        self.secretReference = secretReference
        self.isEnabled = isEnabled
        self.note = note
        self.tags = tags
    }

    private enum CodingKeys: String, CodingKey {
        case name, value, secretReference, isEnabled, note, tags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        value = try container.decodeIfPresent(String.self, forKey: .value)
        secretReference = try container.decodeIfPresent(String.self, forKey: .secretReference)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        note = try container.decodeIfPresent(String.self, forKey: .note)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
    }
}

public struct MCPEntryPointOption: Codable, Hashable, Sendable, Identifiable {
    public var id: String { binName ?? entryPoint }
    public internal(set) var binName: String?
    public internal(set) var entryPoint: String
}

public struct MCPServerDescriptor: Codable, Hashable, Sendable, Identifiable {
    public internal(set) var id: UUID
    public internal(set) var remoteConfiguration: MCPRemoteServerConfiguration?
    public var transportKind: MCPServerTransportKind {
        remoteConfiguration == nil ? .embeddedNode : .remoteHTTPS
    }
    public internal(set) var slug: String
    public internal(set) var displayName: String
    public internal(set) var packageName: String
    public internal(set) var requestedVersion: String?
    public internal(set) var resolvedVersion: String
    public internal(set) var entryPoint: String
    public internal(set) var entryPointRelativePath: String?
    public internal(set) var binName: String?
    public internal(set) var entryPointOptions: [MCPEntryPointOption]?
    public internal(set) var arguments: [String]
    public internal(set) var environment: [MCPEnvironmentVariable]
    public internal(set) var packageRoot: String
    public internal(set) var integrity: String?
    public internal(set) var installedAt: Date
    public internal(set) var updatedAt: Date
    public internal(set) var isGloballyEnabled: Bool
    public internal(set) var isEnabledForNewChats: Bool
    public internal(set) var autoStart: Bool
    public internal(set) var compatibility: MCPCompatibilityReport
    public internal(set) var installedSize: Int64
    public internal(set) var cachedToolCount: Int

    public internal(set) var preloadOnLaunch: Bool {
        get { autoStart }
        set { autoStart = newValue }
    }

    init(
        id: UUID = UUID(),
        slug: String,
        displayName: String,
        packageName: String,
        requestedVersion: String? = nil,
        resolvedVersion: String,
        entryPoint: String,
        entryPointRelativePath: String? = nil,
        binName: String? = nil,
        entryPointOptions: [MCPEntryPointOption]? = nil,
        arguments: [String] = [],
        environment: [MCPEnvironmentVariable] = [],
        packageRoot: String,
        integrity: String? = nil,
        installedAt: Date = .now,
        updatedAt: Date = .now,
        isGloballyEnabled: Bool = true,
        isEnabledForNewChats: Bool = true,
        autoStart: Bool = false,
        compatibility: MCPCompatibilityReport,
        installedSize: Int64 = 0,
        cachedToolCount: Int = 0
    ) {
        self.id = id
        self.remoteConfiguration = nil
        self.slug = slug
        self.displayName = displayName
        self.packageName = packageName
        self.requestedVersion = requestedVersion
        self.resolvedVersion = resolvedVersion
        self.entryPoint = entryPoint
        self.entryPointRelativePath = entryPointRelativePath
        self.binName = binName
        self.entryPointOptions = entryPointOptions
        self.arguments = arguments
        self.environment = environment
        self.packageRoot = packageRoot
        self.integrity = integrity
        self.installedAt = installedAt
        self.updatedAt = updatedAt
        self.isGloballyEnabled = isGloballyEnabled
        self.isEnabledForNewChats = isEnabledForNewChats
        self.autoStart = autoStart
        self.compatibility = compatibility
        self.installedSize = installedSize
        self.cachedToolCount = cachedToolCount
    }

    /// Register an HTTPS resource in the original server registry. Installed-code
    /// fields are inapplicable and are omitted entirely from this wire variant.
    public init(
        remoteConfiguration: MCPRemoteServerConfiguration,
        displayName: String,
        id: UUID = UUID(),
        isGloballyEnabled: Bool = true,
        isEnabledForNewChats: Bool = false,
        autoStart: Bool = false
    ) throws {
        self.init(
            id: id, slug: "remote-" + id.uuidString.lowercased(),
            displayName: try MCPRemoteServerSettings.validateDisplayName(displayName),
            packageName: "", resolvedVersion: "", entryPoint: "", packageRoot: "",
            isGloballyEnabled: isGloballyEnabled,
            isEnabledForNewChats: isEnabledForNewChats,
            autoStart: autoStart, compatibility: .pendingProbe
        )
        self.remoteConfiguration = remoteConfiguration
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case transportKind
        case remoteConfiguration
        case slug
        case displayName
        case packageName
        case requestedVersion
        case resolvedVersion
        case entryPoint
        case entryPointRelativePath
        case binName
        case entryPointOptions
        case arguments
        case environment
        case packageRoot
        case integrity
        case installedAt
        case updatedAt
        case isGloballyEnabled
        case isEnabledForNewChats
        case autoStart
        case compatibility
        case installedSize
        case cachedToolCount
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try values.decodeIfPresent(MCPServerTransportKind.self, forKey: .transportKind)
        if kind == .remoteHTTPS {
            let installedKeys: [CodingKeys] = [
                .packageName, .requestedVersion, .resolvedVersion, .entryPoint,
                .entryPointRelativePath, .binName, .entryPointOptions, .arguments,
                .environment, .packageRoot, .integrity, .compatibility, .installedSize
            ]
            guard !installedKeys.contains(where: values.contains) else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Remote MCP records cannot contain installed code or environment credentials."
                ))
            }
            self = try Self(
                remoteConfiguration: values.decode(MCPRemoteServerConfiguration.self, forKey: .remoteConfiguration),
                displayName: values.decode(String.self, forKey: .displayName),
                id: values.decode(UUID.self, forKey: .id),
                isGloballyEnabled: values.decodeIfPresent(Bool.self, forKey: .isGloballyEnabled) ?? true,
                isEnabledForNewChats: values.decodeIfPresent(Bool.self, forKey: .isEnabledForNewChats) ?? false,
                autoStart: values.decodeIfPresent(Bool.self, forKey: .autoStart) ?? false
            )
            if let savedSlug = try values.decodeIfPresent(String.self, forKey: .slug), savedSlug != slug {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Remote MCP namespace does not match its server identifier."
                ))
            }
            installedAt = try values.decodeIfPresent(Date.self, forKey: .installedAt) ?? .distantPast
            updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? installedAt
            cachedToolCount = try values.decodeIfPresent(Int.self, forKey: .cachedToolCount) ?? 0
            return
        }
        guard !values.contains(.remoteConfiguration) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "A remote MCP resource requires its explicit transport kind."
            ))
        }
        remoteConfiguration = nil

        // These values identify installed code and must never be fabricated when
        // persisted data is damaged.
        id = try values.decode(UUID.self, forKey: .id)
        packageName = try values.decode(String.self, forKey: .packageName)
        resolvedVersion = try values.decode(String.self, forKey: .resolvedVersion)
        entryPoint = try values.decode(String.self, forKey: .entryPoint)
        entryPointRelativePath = try values.decodeIfPresent(
            String.self,
            forKey: .entryPointRelativePath
        )

        slug = try values.decodeIfPresent(String.self, forKey: .slug) ?? packageName
        displayName = try values.decodeIfPresent(String.self, forKey: .displayName) ?? packageName
        requestedVersion = try values.decodeIfPresent(String.self, forKey: .requestedVersion)
        binName = try values.decodeIfPresent(String.self, forKey: .binName)
        entryPointOptions = try values.decodeIfPresent([MCPEntryPointOption].self, forKey: .entryPointOptions)
        arguments = try values.decodeIfPresent([String].self, forKey: .arguments) ?? []
        environment = try values.decodeIfPresent([MCPEnvironmentVariable].self, forKey: .environment) ?? []
        packageRoot = try values.decodeIfPresent(String.self, forKey: .packageRoot)
            ?? URL(fileURLWithPath: entryPoint).deletingLastPathComponent().path
        integrity = try values.decodeIfPresent(String.self, forKey: .integrity)
        installedAt = try values.decodeIfPresent(Date.self, forKey: .installedAt) ?? .distantPast
        updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? installedAt
        isGloballyEnabled = try values.decodeIfPresent(Bool.self, forKey: .isGloballyEnabled) ?? true
        isEnabledForNewChats = try values.decodeIfPresent(Bool.self, forKey: .isEnabledForNewChats) ?? true
        autoStart = try values.decodeIfPresent(Bool.self, forKey: .autoStart) ?? false
        compatibility = try values.decodeIfPresent(MCPCompatibilityReport.self, forKey: .compatibility) ?? .pendingProbe
        installedSize = try values.decodeIfPresent(Int64.self, forKey: .installedSize) ?? 0
        cachedToolCount = try values.decodeIfPresent(Int.self, forKey: .cachedToolCount) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(slug, forKey: .slug)
        try values.encode(displayName, forKey: .displayName)
        try values.encode(installedAt, forKey: .installedAt)
        try values.encode(updatedAt, forKey: .updatedAt)
        try values.encode(isGloballyEnabled, forKey: .isGloballyEnabled)
        try values.encode(isEnabledForNewChats, forKey: .isEnabledForNewChats)
        try values.encode(autoStart, forKey: .autoStart)
        try values.encode(cachedToolCount, forKey: .cachedToolCount)
        if let remoteConfiguration {
            try values.encode(MCPServerTransportKind.remoteHTTPS, forKey: .transportKind)
            try values.encode(remoteConfiguration, forKey: .remoteConfiguration)
            return
        }
        try values.encode(packageName, forKey: .packageName)
        try values.encodeIfPresent(requestedVersion, forKey: .requestedVersion)
        try values.encode(resolvedVersion, forKey: .resolvedVersion)
        try values.encode(entryPoint, forKey: .entryPoint)
        try values.encodeIfPresent(entryPointRelativePath, forKey: .entryPointRelativePath)
        try values.encodeIfPresent(binName, forKey: .binName)
        try values.encodeIfPresent(entryPointOptions, forKey: .entryPointOptions)
        try values.encode(arguments, forKey: .arguments)
        try values.encode(environment, forKey: .environment)
        try values.encode(packageRoot, forKey: .packageRoot)
        try values.encodeIfPresent(integrity, forKey: .integrity)
        try values.encode(compatibility, forKey: .compatibility)
        try values.encode(installedSize, forKey: .installedSize)
    }
}
