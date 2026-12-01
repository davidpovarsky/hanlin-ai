import Foundation
import HanlinPlatformContracts

/// Read-only projections of the host's ORIGINAL catalogs. They carry no execution
/// grants, secrets, provider endpoints, session identities or connection closures.
public struct HanlinAgentAuthoringInventory: Codable, Hashable, Sendable {
    public struct Model: Codable, Hashable, Sendable, Identifiable {
        public let id: UUID
        public let reference: HanlinModelReference
        public let title: String
        public let features: [HanlinAgentModelFeature]
        public let unavailabilityReason: String?
        public init(id: UUID, reference: HanlinModelReference, title: String,
                    features: [HanlinAgentModelFeature], unavailabilityReason: String? = nil) {
            self.id = id; self.reference = reference; self.title = title
            self.features = features; self.unavailabilityReason = unavailabilityReason
        }
    }
    public struct Presentation: Codable, Hashable, Sendable {
        public let id: String
        public let version: Int
        public let shellID: String
        public let catalogIDs: [String]
        public init(id: String, version: Int, shellID: String, catalogIDs: [String]) {
            self.id = id; self.version = version; self.shellID = shellID; self.catalogIDs = catalogIDs
        }
    }
    public struct MiniApp: Codable, Hashable, Sendable {
        public let id: String
        public let title: String
        public let engine: String
        public let appEntrypoints: [String]
        public init(id: String, title: String, engine: String, appEntrypoints: [String]) {
            self.id = id; self.title = title; self.engine = engine; self.appEntrypoints = appEntrypoints
        }
    }
    public struct ComponentLibrary: Codable, Hashable, Sendable {
        public let id: String
        public let version: Int
        public let componentNames: [String]
        public let modelInstructions: String
        public init(id: String, version: Int, componentNames: [String], modelInstructions: String) {
            self.id = id; self.version = version; self.componentNames = componentNames
            self.modelInstructions = modelInstructions
        }
    }
    public struct Agent: Codable, Hashable, Sendable {
        public let id: UUID
        public let revision: Int
        public let name: String
        public let summary: String
        public let roles: [String]
        public let model: HanlinModelReference
        public init(profile: HanlinAgentProfile) {
            id = profile.id; revision = profile.revision; name = profile.name
            summary = profile.summary; roles = profile.roles; model = profile.model
        }
    }
    public struct Knowledge: Codable, Hashable, Sendable {
        public let reference: String
        public let title: String
        public init(reference: String, title: String) { self.reference = reference; self.title = title }
    }
    public struct AppleOperation: Codable, Hashable, Sendable {
        public let operationID: String
        public let title: String
        public let frameworks: [String]
        public let requestSchemaJSON: String
        public let implementationStatus: String
        public let runtimeAvailability: String
        public let sourcePath: String
        public let documentationURLs: [String]
        public init(operationID: String, title: String, frameworks: [String], requestSchemaJSON: String,
                    implementationStatus: String, runtimeAvailability: String, sourcePath: String,
                    documentationURLs: [String]) {
            self.operationID = operationID; self.title = title; self.frameworks = frameworks
            self.requestSchemaJSON = requestSchemaJSON; self.implementationStatus = implementationStatus
            self.runtimeAvailability = runtimeAvailability; self.sourcePath = sourcePath
            self.documentationURLs = documentationURLs
        }
    }
    public let capturedAt: Date
    public let models: [Model]
    public let capabilities: [HanlinComposerCapabilityDescriptor]
    public let appleOperations: [AppleOperation]
    public let presentations: [Presentation]
    public let componentLibraries: [ComponentLibrary]
    public var componentCatalogIDs: [String] { componentLibraries.map(\.id) }
    public let miniApps: [MiniApp]
    public let agents: [Agent]
    public let knowledge: [Knowledge]
    public init(capturedAt: Date = Date(), models: [Model], capabilities: [HanlinComposerCapabilityDescriptor],
                appleOperations: [AppleOperation] = [], presentations: [Presentation] = [],
                componentLibraries: [ComponentLibrary] = [], miniApps: [MiniApp] = [], agents: [Agent] = [],
                knowledge: [Knowledge] = []) {
        self.capturedAt = capturedAt; self.models = models; self.capabilities = capabilities
        self.appleOperations = appleOperations; self.presentations = presentations
        self.componentLibraries = componentLibraries; self.miniApps = miniApps
        self.agents = agents; self.knowledge = knowledge
    }
}

/// A missing component is a proposal for authoring, never an invented installed
/// capability, a completed install, or a permission to run external code.
public struct HanlinAgentComponentProposal: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Hashable, Sendable {
        case tool, appleAPI, skill, mcp, miniApp, agent, knowledge, presentation, model
    }
    public var kind: Kind
    public var title: String
    public var explanation: String
    public init(kind: Kind, title: String, explanation: String) {
        self.kind = kind; self.title = title; self.explanation = explanation
    }
}

/// The model emits the ORIGINAL profile Codable contract. No second profile
/// schema, dispatcher, tool implementation or persistent authoring store is created.
public struct HanlinAgentCreationProposal: Codable, Hashable, Sendable {
    public var profile: HanlinAgentProfile
    public var explanation: String
    public var missingComponents: [HanlinAgentComponentProposal]
    public init(profile: HanlinAgentProfile, explanation: String = "",
                missingComponents: [HanlinAgentComponentProposal] = []) {
        self.profile = profile; self.explanation = explanation; self.missingComponents = missingComponents
    }

    /// Strict whole-response JSON. No extraction from prose or substitution of a
    /// current/default profile when the actual provider returns an invalid draft.
    public static func decode(_ data: Data, expectedProfileID: UUID, expectedRevision: Int) throws -> Self {
        _ = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        let result = try JSONDecoder().decode(Self.self, from: data)
        guard result.profile.id == expectedProfileID else { throw HanlinAgentProfileError.identityMismatch }
        guard result.profile.revision == expectedRevision else { throw HanlinAgentProfileError.revisionConflict }
        try result.profile.validate()
        guard result.missingComponents.allSatisfy({
            !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !$0.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { throw HanlinAgentProfileError.invalid("A proposed missing component needs a title and explanation.") }
        return result
    }
}

public struct HanlinAgentAuthoringReport: Codable, Hashable, Sendable {
    public struct Finding: Codable, Hashable, Sendable {
        public enum State: String, Codable, Hashable, Sendable {
            case declared, requiresRuntimeCheck, unavailable, invalid, unsupported
        }
        public let field: String
        public let reference: String
        public let source: String
        public let state: State
        public let explanation: String
        public var blocksSave: Bool { state == .unavailable || state == .invalid || state == .unsupported }
        public init(field: String, reference: String, source: String, state: State, explanation: String) {
            self.field = field; self.reference = reference; self.source = source
            self.state = state; self.explanation = explanation
        }
    }
    public let checkedAt: Date
    public let findings: [Finding]
    public var canSave: Bool { !findings.contains(where: \.blocksSave) }
    public init(checkedAt: Date = Date(), findings: [Finding]) { self.checkedAt = checkedAt; self.findings = findings }
}
