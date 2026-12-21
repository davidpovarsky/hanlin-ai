import Foundation

public enum OpenUIRenderTarget: String, Codable, CaseIterable, Hashable, Sendable {
    case react, swiftui
}

public enum PresentationAnswerMode: String, Codable, Hashable, Sendable {
    case mixedMarkdownOpenUI, fullOpenUI
}

public enum SourcePresentation: String, Codable, Hashable, Sendable {
    case sentenceAndAnswer, sidebar
}

/// Every reference is pinned. Registering v2 does not rewrite a v1 conversation.
public struct PresentationReference: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let version: Int
    public init(_ id: String, version: Int = 1) { self.id = id; self.version = version }
    public var key: String { "\(id)@\(version)" }
}

public struct PresentationProfile: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let version: Int
    public let shellID: String
    public let catalogIDs: [PresentationReference]
    public let themeID: String
    public let motionPresetID: String
    public let answerMode: PresentationAnswerMode
    public let capabilities: Set<String>
    public let renderTargets: Set<OpenUIRenderTarget>
    public let sourcePresentation: SourcePresentation

    public init(id: String, version: Int = 1, shellID: String,
                catalogIDs: [PresentationReference], themeID: String = "system",
                motionPresetID: String = "v1.relaxed", answerMode: PresentationAnswerMode = .mixedMarkdownOpenUI,
                capabilities: Set<String> = [], renderTargets: Set<OpenUIRenderTarget> = [.react, .swiftui],
                sourcePresentation: SourcePresentation = .sentenceAndAnswer) {
        self.id = id; self.version = version; self.shellID = shellID; self.catalogIDs = catalogIDs
        self.themeID = themeID; self.motionPresetID = motionPresetID; self.answerMode = answerMode
        self.capabilities = capabilities; self.renderTargets = renderTargets
        self.sourcePresentation = sourcePresentation
    }
    public var reference: PresentationReference { .init(id, version: version) }
}

public struct ConversationPresentationAssignment: Codable, Hashable, Sendable {
    public let conversationID: UUID
    public let profile: PresentationReference
    public init(conversationID: UUID, profile: PresentationReference) {
        self.conversationID = conversationID; self.profile = profile
    }
}

/// Schemas/examples are supplied by the catalog's actual implementation. A shell
/// controls layout; the catalog controls what the model can put inside a part.
public struct ComponentCatalogDescriptor: Codable, Hashable, Sendable {
    public let reference: PresentationReference
    public let renderTargets: Set<OpenUIRenderTarget>
    public let componentNames: [String]
    public let modelInstructions: String
    /// Optional descriptive metadata; never an installation or action-authority grant.
    public let componentDefinitions: [HanlinComponentDefinition]

    public init(reference: PresentationReference, renderTargets: Set<OpenUIRenderTarget>,
                componentNames: [String], modelInstructions: String,
                componentDefinitions: [HanlinComponentDefinition] = []) {
        self.reference = reference; self.renderTargets = renderTargets
        self.componentNames = componentNames; self.modelInstructions = modelInstructions
        self.componentDefinitions = componentDefinitions
    }

    private enum CodingKeys: String, CodingKey {
        case reference, renderTargets, componentNames, modelInstructions, componentDefinitions
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let reference = try container.decode(PresentationReference.self, forKey: .reference)
        let targets = try container.decode(Set<OpenUIRenderTarget>.self, forKey: .renderTargets)
        let names = try container.decode([String].self, forKey: .componentNames)
        let instructions = try container.decode(String.self, forKey: .modelInstructions)
        let definitions: [HanlinComponentDefinition]
        if container.contains(.componentDefinitions) {
            // A present null is malformed, not an alias for the old absent field.
            definitions = try container.decode([HanlinComponentDefinition].self, forKey: .componentDefinitions)
        } else {
            definitions = []
        }
        self.init(reference: reference, renderTargets: targets, componentNames: names,
                  modelInstructions: instructions, componentDefinitions: definitions)
        try validateComponentDefinitions()
    }

    public func encode(to encoder: any Encoder) throws {
        try validateComponentDefinitions()
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(reference, forKey: .reference)
        try container.encode(renderTargets, forKey: .renderTargets)
        try container.encode(componentNames, forKey: .componentNames)
        try container.encode(modelInstructions, forKey: .modelInstructions)
        if !componentDefinitions.isEmpty {
            try container.encode(componentDefinitions, forKey: .componentDefinitions)
        }
    }

    /// Checks only metadata/catalog consistency. The original protocol still owns
    /// schema validation, installed implementations, state, effects and admission.
    public func validateComponentDefinitions() throws {
        guard !componentDefinitions.isEmpty else { return }
        let names = Set(componentNames)
        var mappings: Set<HanlinComponentProtocolMapping> = []
        for definition in componentDefinitions {
            try definition.validateMetadata()
            guard definition.mapping.catalog == reference else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "mapping.catalog", reason: "mapping must name its containing catalog reference"
                )
            }
            guard names.contains(definition.mapping.typeName) else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "mapping.typeName", reason: "mapping type must occur in the catalog's component names"
                )
            }
            guard definition.requirements.renderTargets.isSubset(of: renderTargets) else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "requirements.renderTargets", reason: "component targets must be catalog targets"
                )
            }
            guard mappings.insert(definition.mapping).inserted else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "componentDefinitions", reason: "a wire mapping may have only one metadata definition"
                )
            }
        }
    }
}

public struct ShellDescriptor: Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let usesSourcesSidebar: Bool
    public init(id: String, title: String, usesSourcesSidebar: Bool = false) {
        self.id = id; self.title = title; self.usesSourcesSidebar = usesSourcesSidebar
    }
}

public struct HostPresentationDescriptor: Codable, Hashable, Sendable {
    public let appID: String
    public let defaultProfile: PresentationReference
    public let availableProfiles: [PresentationProfile]
    public let catalogProviders: [ComponentCatalogDescriptor]
    public let shells: [ShellDescriptor]
    public let hostCapabilities: Set<String>
    public let renderTargets: Set<OpenUIRenderTarget>
    /// Current host display tokens; never persisted into historical profile snapshots.
    public let surface: HostSurfaceDescriptor?
    /// Optional defaults for newly selected content; explicit conversation profiles win.
    public let contentProfiles: [HostContentProfileBinding]?
    public init(appID: String, defaultProfile: PresentationReference,
                availableProfiles: [PresentationProfile], catalogProviders: [ComponentCatalogDescriptor],
                shells: [ShellDescriptor], hostCapabilities: Set<String>,
                renderTargets: Set<OpenUIRenderTarget> = [.react, .swiftui]) {
        self.init(appID: appID, defaultProfile: defaultProfile, availableProfiles: availableProfiles,
            catalogProviders: catalogProviders, shells: shells, hostCapabilities: hostCapabilities,
            renderTargets: renderTargets, surface: nil)
    }

    /// Current-host tokens are explicit so the original seven-parameter reference remains valid.
    public init(appID: String, defaultProfile: PresentationReference,
                availableProfiles: [PresentationProfile], catalogProviders: [ComponentCatalogDescriptor],
                shells: [ShellDescriptor], hostCapabilities: Set<String>,
                renderTargets: Set<OpenUIRenderTarget> = [.react, .swiftui],
                surface: HostSurfaceDescriptor?, contentProfiles: [HostContentProfileBinding]? = nil) {
        self.appID = appID; self.defaultProfile = defaultProfile; self.availableProfiles = availableProfiles
        self.catalogProviders = catalogProviders; self.shells = shells
        self.hostCapabilities = hostCapabilities; self.renderTargets = renderTargets
        self.surface = surface; self.contentProfiles = contentProfiles
    }
}

/// Persist this snapshot with each message. Displaying historical content never
/// reauthorizes an action; the original Host must check live authority each time.
public struct ResolvedPresentationProfile: Codable, Hashable, Sendable {
    public let appID: String
    public let profile: PresentationProfile
    public let shell: ShellDescriptor
    public let catalogs: [ComponentCatalogDescriptor]
    public let capabilities: Set<String>
    public let renderTargets: Set<OpenUIRenderTarget>
}

public enum PresentationResolutionError: Error, Equatable, Sendable {
    case conversationMismatch, profileUnavailable, shellUnavailable, catalogUnavailable(String)
    case duplicateRegistration(String), unsupportedRenderTarget
}

public struct ComponentCatalogRegistry: Sendable {
    private var catalogs: [PresentationReference: ComponentCatalogDescriptor] = [:]
    public init(_ descriptors: [ComponentCatalogDescriptor] = []) throws {
        for descriptor in descriptors { try register(descriptor) }
    }
    public mutating func register(_ descriptor: ComponentCatalogDescriptor) throws {
        try descriptor.validateComponentDefinitions()
        if let old = catalogs[descriptor.reference], old != descriptor {
            throw PresentationResolutionError.duplicateRegistration(descriptor.reference.key)
        }
        catalogs[descriptor.reference] = descriptor
    }
    public func catalog(_ reference: PresentationReference) throws -> ComponentCatalogDescriptor {
        guard let result = catalogs[reference] else { throw PresentationResolutionError.catalogUnavailable(reference.key) }
        return result
    }
}

public struct ShellRegistry: Sendable {
    private var shells: [String: ShellDescriptor] = [:]
    public init(_ descriptors: [ShellDescriptor] = []) throws {
        for descriptor in descriptors {
            if let old = shells[descriptor.id], old != descriptor {
                throw PresentationResolutionError.duplicateRegistration(descriptor.id)
            }
            shells[descriptor.id] = descriptor
        }
    }
    public func shell(_ id: String) throws -> ShellDescriptor {
        guard let value = shells[id] else { throw PresentationResolutionError.shellUnavailable }
        return value
    }
}

public enum ProfileResolver {
    public static func resolve(host: HostPresentationDescriptor, conversationID: UUID,
                               assignment: ConversationPresentationAssignment? = nil) throws -> ResolvedPresentationProfile {
        try resolve(host: host, conversationID: conversationID, assignment: assignment, contentKind: nil)
    }

    /// Explicit conversation assignment > matching content default > host default.
    /// All selected references still pass the original registry/capability checks.
    public static func resolve(host: HostPresentationDescriptor, conversationID: UUID,
                               assignment: ConversationPresentationAssignment? = nil,
                               contentKind: HostPresentationContentKind?) throws -> ResolvedPresentationProfile {
        if let assignment, assignment.conversationID != conversationID {
            throw PresentationResolutionError.conversationMismatch
        }
        let reference: PresentationReference
        if let assignment {
            reference = assignment.profile
        } else if let contentKind {
            let bindings = (host.contentProfiles ?? []).filter { $0.contentKind == contentKind }
            if Set(bindings.map(\.profile)).count > 1 {
                throw PresentationResolutionError.duplicateRegistration("content:" + contentKind.rawValue)
            }
            reference = bindings.first?.profile ?? host.defaultProfile
        } else {
            reference = host.defaultProfile
        }
        guard let profile = host.availableProfiles.first(where: { $0.reference == reference }) else {
            throw PresentationResolutionError.profileUnavailable
        }
        if host.availableProfiles.contains(where: { $0.reference == reference && $0 != profile }) {
            throw PresentationResolutionError.duplicateRegistration(reference.key)
        }
        let shell = try ShellRegistry(host.shells).shell(profile.shellID)
        let registry = try ComponentCatalogRegistry(host.catalogProviders)
        let catalogs = try profile.catalogIDs.map { try registry.catalog($0) }
        let catalogTargets = catalogs.reduce(into: Set<OpenUIRenderTarget>()) { $0.formUnion($1.renderTargets) }
        let targets = profile.renderTargets.intersection(host.renderTargets).intersection(catalogTargets)
        return .init(appID: host.appID, profile: profile, shell: shell, catalogs: catalogs,
                     capabilities: profile.capabilities.intersection(host.hostCapabilities), renderTargets: targets)
    }
}
