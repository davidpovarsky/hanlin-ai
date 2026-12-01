import Foundation
import HanlinPlatformContracts

/// User-selected visibility is independent from live host availability and OS permission.
public enum HanlinAgentToolExposure: String, Codable, CaseIterable, Hashable, Sendable {
    case direct, deferred, disabled
}

public struct HanlinAgentToolSelection: Codable, Hashable, Sendable, Identifiable {
    public var attachment: HanlinCapabilityAttachment
    public var exposure: HanlinAgentToolExposure
    public var id: String { attachment.selectionKey }
    public init(attachment: HanlinCapabilityAttachment, exposure: HanlinAgentToolExposure = .deferred) {
        self.attachment = attachment
        self.exposure = exposure
    }
}

public enum HanlinAgentMemoryScope: String, Codable, CaseIterable, Hashable, Sendable {
    case conversation, agent, shared, off
}

public struct HanlinAgentHomeConfiguration: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Hashable, Sendable {
        case standard, starterPrompts, openUI, miniApp
    }
    public var kind: Kind
    public var catalogID: String?
    public var entrypointID: String?
    public var content: HanlinJSONValue
    public init(kind: Kind = .standard, catalogID: String? = nil, entrypointID: String? = nil,
                content: HanlinJSONValue = .object([:])) {
        self.kind = kind; self.catalogID = catalogID; self.entrypointID = entrypointID; self.content = content
    }
}

public struct HanlinAgentChildReference: Codable, Hashable, Sendable, Identifiable {
    public var agentID: UUID
    public var revision: Int?
    public var role: String
    public var instructions: String
    public var id: UUID { agentID }
    public init(agentID: UUID, revision: Int? = nil, role: String = "", instructions: String = "") {
        self.agentID = agentID; self.revision = revision; self.role = role; self.instructions = instructions
    }
}

/// nil values mean no user-imposed bound. Actual provider and device limits still apply.
public struct HanlinAgentRuntimeConfiguration: Codable, Hashable, Sendable {
    public var maxSteps: Int?
    public var maxConcurrentChildren: Int?
    public var timeoutSeconds: Double?
    public var temperature: Double?
    public var reasoningEffort: String?
    public var responseSchema: HanlinJSONValue?
    public var fallbackModel: HanlinModelReference?
    public var allowsDynamicChildren: Bool
    public init(maxSteps: Int? = nil, maxConcurrentChildren: Int? = nil, timeoutSeconds: Double? = nil,
                temperature: Double? = nil, reasoningEffort: String? = nil,
                responseSchema: HanlinJSONValue? = nil, fallbackModel: HanlinModelReference? = nil,
                allowsDynamicChildren: Bool = false) {
        self.maxSteps = maxSteps; self.maxConcurrentChildren = maxConcurrentChildren
        self.timeoutSeconds = timeoutSeconds; self.temperature = temperature; self.reasoningEffort = reasoningEffort
        self.responseSchema = responseSchema; self.fallbackModel = fallbackModel
        self.allowsDynamicChildren = allowsDynamicChildren
    }
}

public struct HanlinAgentToolExport: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var summary: String
    public var inputSchema: HanlinJSONValue
    public var outputSchema: HanlinJSONValue?
    public var exposure: HanlinAgentToolExposure
    public var instructions: String
    public init(id: String, title: String, summary: String = "",
                inputSchema: HanlinJSONValue = .object(["type": .string("object"),
                    "properties": .object(["task": .object(["type": .string("string")])]),
                    "required": .array([.string("task")])]),
                outputSchema: HanlinJSONValue? = nil, exposure: HanlinAgentToolExposure = .deferred,
                instructions: String = "") {
        self.id = id; self.title = title; self.summary = summary; self.inputSchema = inputSchema
        self.outputSchema = outputSchema; self.exposure = exposure; self.instructions = instructions
    }
}

public enum HanlinAgentProfileError: Error, Equatable, Sendable, LocalizedError {
    case unsupportedSchema(Int), invalid(String), identityMismatch, revisionConflict, missingRevision(Int)
    public var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version): "Agent profile version \(version) is not supported."
        case .invalid(let reason): reason
        case .identityMismatch: "The agent profile belongs to a different agent."
        case .revisionConflict: "The agent changed while it was being edited. Reload the current profile."
        case .missingRevision(let revision): "Agent revision \(revision) is unavailable."
        }
    }
}

/// A credential-free value snapshot. The app persists this in its existing AllModels row;
/// SDK hosts retain it in their own stores. This is not a second model registry or engine.
public struct HanlinAgentProfile: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1
    public var schemaVersion: Int
    public var id: UUID
    public var revision: Int
    public var name: String
    public var icon: String
    public var summary: String
    public var instructions: String
    public var model: HanlinModelReference
    public var tools: [HanlinAgentToolSelection]
    public var defaultToolExposure: HanlinAgentToolExposure
    public var freeAPIAccess: Bool
    public var appleOperationIDs: [String]?
    public var knowledgeReferences: [String]
    public var memoryScope: HanlinAgentMemoryScope
    public var suggestedStarters: [String]
    public var presentationProfileID: String?
    public var presentationProfileVersion: Int?
    public var home: HanlinAgentHomeConfiguration
    public var children: [HanlinAgentChildReference]
    public var roles: [String]
    public var teams: [HanlinAgentTeamDefinition]
    public var runtime: HanlinAgentRuntimeConfiguration
    public var toolExports: [HanlinAgentToolExport]
    public var workflows: [HanlinAgentWorkflowDefinition]
    public var triggers: [HanlinAgentTriggerDefinition]

    public init(id: UUID = UUID(), revision: Int = 1, name: String, icon: String = "",
                summary: String = "", instructions: String = "", model: HanlinModelReference,
                tools: [HanlinAgentToolSelection] = [], defaultToolExposure: HanlinAgentToolExposure = .deferred,
                freeAPIAccess: Bool = true, appleOperationIDs: [String]? = nil, knowledgeReferences: [String] = [],
                memoryScope: HanlinAgentMemoryScope = .conversation, suggestedStarters: [String] = [],
                presentationProfileID: String? = nil, presentationProfileVersion: Int? = nil,
                home: HanlinAgentHomeConfiguration = .init(), children: [HanlinAgentChildReference] = [],
                runtime: HanlinAgentRuntimeConfiguration = .init(), toolExports: [HanlinAgentToolExport] = [],
                workflows: [HanlinAgentWorkflowDefinition] = [], triggers: [HanlinAgentTriggerDefinition] = [],
                roles: [String] = [], teams: [HanlinAgentTeamDefinition] = []) {
        self.schemaVersion = Self.currentSchemaVersion; self.id = id; self.revision = revision
        self.name = name; self.icon = icon; self.summary = summary; self.instructions = instructions
        self.model = model; self.tools = tools; self.defaultToolExposure = defaultToolExposure
        self.freeAPIAccess = freeAPIAccess; self.appleOperationIDs = appleOperationIDs; self.knowledgeReferences = knowledgeReferences
        self.memoryScope = memoryScope; self.suggestedStarters = suggestedStarters
        self.presentationProfileID = presentationProfileID; self.presentationProfileVersion = presentationProfileVersion
        self.home = home; self.children = children; self.runtime = runtime; self.toolExports = toolExports
        self.workflows = workflows; self.triggers = triggers; self.roles = roles; self.teams = teams
    }

    public func validate() throws {
        guard schemaVersion == Self.currentSchemaVersion else { throw HanlinAgentProfileError.unsupportedSchema(schemaVersion) }
        guard revision > 0 else { throw HanlinAgentProfileError.invalid("Agent revision must be positive.") }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAgentProfileError.invalid("Enter an agent name.")
        }
        guard !model.provider.isEmpty, !model.modelID.isEmpty else {
            throw HanlinAgentProfileError.invalid("Choose an available base model.")
        }
        guard Set(tools.map(\.id)).count == tools.count else {
            throw HanlinAgentProfileError.invalid("Each capability action can have only one exposure setting.")
        }
        guard Set(children.map(\.agentID)).count == children.count,
              !children.contains(where: { $0.agentID == id }) else {
            throw HanlinAgentProfileError.invalid("A child must be distinct from its parent and other children.")
        }
        guard children.allSatisfy({ $0.revision.map { $0 > 0 } ?? true }) else {
            throw HanlinAgentProfileError.invalid("Child revisions must be positive.")
        }
        guard (presentationProfileID == nil) == (presentationProfileVersion == nil),
              presentationProfileVersion.map({ $0 > 0 }) ?? true else {
            throw HanlinAgentProfileError.invalid("Choose a complete versioned presentation profile.")
        }
        guard runtime.maxSteps.map({ $0 > 0 }) ?? true,
              runtime.maxConcurrentChildren.map({ $0 > 0 }) ?? true,
              runtime.timeoutSeconds.map({ $0.isFinite && $0 > 0 }) ?? true,
              runtime.temperature.map({ $0.isFinite }) ?? true else {
            throw HanlinAgentProfileError.invalid("Configured execution limits must be positive and finite.")
        }
        guard Set(toolExports.map(\.id)).count == toolExports.count,
              toolExports.allSatisfy({
                  !$0.id.isEmpty && $0.id == $0.id.trimmingCharacters(in: .whitespacesAndNewlines)
                    && $0.id.rangeOfCharacter(from: .controlCharacters) == nil
                    && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else {
            throw HanlinAgentProfileError.invalid("Exported agent actions need unique IDs and titles.")
        }
        for action in toolExports {
            guard case .object = action.inputSchema else {
                throw HanlinAgentProfileError.invalid("An exported action requires an input JSON Schema object.")
            }
            if let output = action.outputSchema { try Self.validateSchemaRoot(output) }
        }
        if let schema = runtime.responseSchema { try Self.validateSchemaRoot(schema) }
        guard roles.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              Set(roles).count == roles.count, Set(teams.map(\.id)).count == teams.count else {
            throw HanlinAgentProfileError.invalid("Agent roles and saved team identifiers must be distinct.")
        }
        for team in teams { try team.validate(ownerAgentID: id) }
        try HanlinAgentWorkflowDefinition.validateLibrary(workflows)
        guard Set(triggers.map(\.id)).count == triggers.count else { throw HanlinAgentProfileError.invalid("Trigger identifiers must be unique.") }
        for trigger in triggers {
            try trigger.validate()
            if trigger.target == .workflow, trigger.agentID == nil || trigger.agentID == id,
               trigger.agentRevision == nil || trigger.agentRevision == revision {
                guard workflows.contains(where: { workflow in workflow.id == trigger.workflowID
                    && (trigger.workflowRevision.map { $0 == workflow.revision } ?? true) }) else {
                    throw HanlinAgentProfileError.invalid("A trigger references an unavailable workflow.")
                }
            }
        }
    }

    private static func validateSchemaRoot(_ schema: HanlinJSONValue) throws {
        switch schema {
        case .object, .bool: break
        default: throw HanlinAgentProfileError.invalid("A JSON Schema must be an object or a boolean schema.")
        }
    }

    public func exportedData() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func imported(from data: Data) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        try value.validate()
        return value
    }

    public func duplicated(id: UUID = UUID(), name: String? = nil) -> Self {
        var copy = self
        copy.id = id; copy.revision = 1
        copy.triggers = triggers.map { original in
            var trigger = original.duplicated()
            if trigger.agentID == self.id { trigger.agentID = id; trigger.agentRevision = nil }
            return trigger
        }
        if let name { copy.name = name }
        return copy
    }

    /// Compare stable references, never model-facing aliases or display names.
    public func exposure(for reference: HanlinCapabilityReference, actionID: String? = nil) -> HanlinAgentToolExposure {
        let candidates = tools.filter {
            $0.attachment.reference.kind == reference.kind
                && $0.attachment.reference.sourceID.lowercased() == reference.sourceID.lowercased()
                && ($0.attachment.reference.capabilityID == reference.capabilityID
                    || $0.attachment.reference.capabilityID == "*")
                && ($0.attachment.actionID == nil || $0.attachment.actionID == actionID)
        }
        // Explicit action and capability selections take precedence over group selections.
        let selected = candidates.sorted {
            let left = ($0.attachment.reference.capabilityID == "*" ? 0 : 2) + ($0.attachment.actionID == nil ? 0 : 1)
            let right = ($1.attachment.reference.capabilityID == "*" ? 0 : 2) + ($1.attachment.actionID == nil ? 0 : 1)
            return left > right
        }.first
        return selected?.exposure ?? defaultToolExposure
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, revision, name, icon, summary, instructions, model, tools, defaultToolExposure
        case freeAPIAccess, appleOperationIDs, knowledgeReferences, memoryScope, suggestedStarters
        case presentationProfileID, presentationProfileVersion, home, children, runtime, toolExports, workflows, triggers, roles, teams
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        id = try c.decode(UUID.self, forKey: .id)
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 1
        name = try c.decode(String.self, forKey: .name)
        model = try c.decode(HanlinModelReference.self, forKey: .model)
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        instructions = try c.decodeIfPresent(String.self, forKey: .instructions) ?? ""
        tools = try c.decodeIfPresent([HanlinAgentToolSelection].self, forKey: .tools) ?? []
        defaultToolExposure = try c.decodeIfPresent(HanlinAgentToolExposure.self, forKey: .defaultToolExposure) ?? .deferred
        freeAPIAccess = try c.decodeIfPresent(Bool.self, forKey: .freeAPIAccess) ?? true
        appleOperationIDs = try c.decodeIfPresent([String].self, forKey: .appleOperationIDs)
        knowledgeReferences = try c.decodeIfPresent([String].self, forKey: .knowledgeReferences) ?? []
        memoryScope = try c.decodeIfPresent(HanlinAgentMemoryScope.self, forKey: .memoryScope) ?? .conversation
        suggestedStarters = try c.decodeIfPresent([String].self, forKey: .suggestedStarters) ?? []
        presentationProfileID = try c.decodeIfPresent(String.self, forKey: .presentationProfileID)
        presentationProfileVersion = try c.decodeIfPresent(Int.self, forKey: .presentationProfileVersion)
        home = try c.decodeIfPresent(HanlinAgentHomeConfiguration.self, forKey: .home) ?? .init()
        children = try c.decodeIfPresent([HanlinAgentChildReference].self, forKey: .children) ?? []
        runtime = try c.decodeIfPresent(HanlinAgentRuntimeConfiguration.self, forKey: .runtime) ?? .init()
        toolExports = try c.decodeIfPresent([HanlinAgentToolExport].self, forKey: .toolExports) ?? []
        workflows = try c.decodeIfPresent([HanlinAgentWorkflowDefinition].self, forKey: .workflows) ?? []
        triggers = try c.decodeIfPresent([HanlinAgentTriggerDefinition].self, forKey: .triggers) ?? []
        roles = try c.decodeIfPresent([String].self, forKey: .roles) ?? []
        teams = try c.decodeIfPresent([HanlinAgentTeamDefinition].self, forKey: .teams) ?? []
    }
}

/// Pinned per-run configuration passed only through the actual execution task.
public enum HanlinAgentProfileContext {
    @TaskLocal public static var current: HanlinAgentProfile?
}
