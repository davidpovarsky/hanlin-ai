import Foundation
import HanlinPlatformContracts

/// Host-reported model support used for routing. A declaration never grants a tool or OS permission.
public enum HanlinAgentModelFeature: String, Codable, CaseIterable, Hashable, Sendable {
    case text, imageInput, audioInput, toolUse, reasoning, imageOutput, audioOutput, structuredOutput
}

public struct HanlinAgentRoutingRule: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var condition: HanlinWorkflowCondition
    public var agentID: UUID
    public init(id: UUID = UUID(), title: String = "", condition: HanlinWorkflowCondition, agentID: UUID) {
        self.id = id; self.title = title; self.condition = condition; self.agentID = agentID
    }
}

/// Automatic routing uses explicit ordered conditions, then unique description/capability relevance.
/// An ambiguous selection needs the caller's choice or the user's explicit fallback.
public struct HanlinAgentRoutingConfiguration: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case manual, automatic, parentManaged }
    public var mode: Mode
    public var candidates: [HanlinAgentChildReference]
    public var rules: [HanlinAgentRoutingRule]
    public var fallbackAgentID: UUID?
    public var requiredModelFeatures: [HanlinAgentModelFeature]
    public var requiredCapabilities: [HanlinCapabilityAttachment]
    public init(mode: Mode = .manual, candidates: [HanlinAgentChildReference] = [],
                rules: [HanlinAgentRoutingRule] = [], fallbackAgentID: UUID? = nil,
                requiredModelFeatures: [HanlinAgentModelFeature] = [],
                requiredCapabilities: [HanlinCapabilityAttachment] = []) {
        self.mode = mode; self.candidates = candidates; self.rules = rules; self.fallbackAgentID = fallbackAgentID
        self.requiredModelFeatures = requiredModelFeatures; self.requiredCapabilities = requiredCapabilities
    }

    public func validate(ownerAgentID: UUID) throws {
        let ids = Set(candidates.map(\.agentID))
        guard !candidates.isEmpty, ids.count == candidates.count, !ids.contains(ownerAgentID),
              candidates.allSatisfy({ $0.revision.map { $0 > 0 } ?? true }),
              Set(rules.map(\.id)).count == rules.count,
              rules.allSatisfy({ ids.contains($0.agentID) }),
              fallbackAgentID.map(ids.contains) ?? true,
              Set(requiredModelFeatures).count == requiredModelFeatures.count,
              Set(requiredCapabilities.map(\.selectionKey)).count == requiredCapabilities.count else {
            throw HanlinAgentProfileError.invalid("Routing requires distinct allowed candidates, valid revisions and an explicit candidate for every rule or fallback.")
        }
    }
}

public struct HanlinAgentTeamMember: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var roles: [String]
    /// Resolves with the original workflow value grammar over /inputs and /goal.
    public var task: HanlinWorkflowValue
    public var agent: HanlinAgentChildReference?
    public var dynamicProfile: HanlinAgentProfile?
    public var routing: HanlinAgentRoutingConfiguration?
    public var dependencies: [UUID]
    public var outputSchema: HanlinJSONValue?
    public init(id: UUID = UUID(), title: String, roles: [String] = [], task: HanlinWorkflowValue,
                agent: HanlinAgentChildReference? = nil, dynamicProfile: HanlinAgentProfile? = nil,
                routing: HanlinAgentRoutingConfiguration? = nil, dependencies: [UUID] = [],
                outputSchema: HanlinJSONValue? = nil) {
        self.id = id; self.title = title; self.roles = roles; self.task = task; self.agent = agent
        self.dynamicProfile = dynamicProfile; self.routing = routing
        self.dependencies = dependencies; self.outputSchema = outputSchema
    }

    public var savedAgentReferences: [HanlinAgentChildReference] {
        agent.map { [$0] } ?? routing?.candidates ?? []
    }

    public func validate(ownerAgentID: UUID) throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              roles.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              Set(roles).count == roles.count,
              [agent != nil, dynamicProfile != nil, routing != nil].filter({ $0 }).count == 1 else {
            throw HanlinAgentProfileError.invalid("Each team member needs a title and exactly one saved agent, dynamic template or router.")
        }
        if let agent {
            guard agent.agentID != ownerAgentID, agent.revision.map({ $0 > 0 }) ?? true else {
                throw HanlinAgentProfileError.invalid("A team cannot delegate to its own owner or an invalid agent revision.")
            }
        }
        if let dynamicProfile {
            guard dynamicProfile.id != ownerAgentID else {
                throw HanlinAgentProfileError.invalid("A dynamic child template must be distinct from its owner.")
            }
            try dynamicProfile.validate()
        }
        if let routing { try routing.validate(ownerAgentID: ownerAgentID) }
        if let outputSchema {
            switch outputSchema {
            case .object, .bool: break
            default: throw HanlinAgentProfileError.invalid("A team output contract must be a JSON Schema object or boolean.")
            }
        }
    }
}

/// A reusable value definition retained with the original agent profile and its revisions.
/// It does not create sessions, stores, grants, or an orchestration engine.
public struct HanlinAgentTeamDefinition: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1
    public enum Scheduling: String, Codable, CaseIterable, Sendable { case parallel, sequential }
    public var schemaVersion: Int
    public var id: UUID
    public var revision: Int
    public var title: String
    public var goal: String
    public var inputSchema: HanlinJSONValue
    public var scheduling: Scheduling
    public var members: [HanlinAgentTeamMember]
    /// Empty selects all terminal members. An explicit reviewer/merge member can own the output.
    public var outputMemberIDs: [UUID]
    public init(id: UUID = UUID(), revision: Int = 1, title: String, goal: String,
                inputSchema: HanlinJSONValue = .object(["type": .string("object")]),
                scheduling: Scheduling = .parallel, members: [HanlinAgentTeamMember] = [],
                outputMemberIDs: [UUID] = []) {
        self.schemaVersion = Self.currentSchemaVersion; self.id = id; self.revision = revision
        self.title = title; self.goal = goal; self.inputSchema = inputSchema; self.scheduling = scheduling
        self.members = members; self.outputMemberIDs = outputMemberIDs
    }

    public var savedAgentReferences: [HanlinAgentChildReference] { members.flatMap(\.savedAgentReferences) }

    public var effectiveDependencies: [UUID: [UUID]] {
        var result: [UUID: [UUID]] = [:]
        for (index, member) in members.enumerated() {
            var dependencies = member.dependencies
            if scheduling == .sequential, index > 0, !dependencies.contains(members[index - 1].id) {
                dependencies.append(members[index - 1].id)
            }
            result[member.id] = dependencies
        }
        return result
    }

    public var effectiveOutputMemberIDs: [UUID] {
        guard outputMemberIDs.isEmpty else { return outputMemberIDs }
        let dependedUpon = Set(effectiveDependencies.values.flatMap { $0 })
        return members.map(\.id).filter { !dependedUpon.contains($0) }
    }

    public func validate(ownerAgentID: UUID) throws {
        guard schemaVersion == Self.currentSchemaVersion, revision > 0,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !members.isEmpty,
              Set(members.map(\.id)).count == members.count else {
            throw HanlinAgentProfileError.invalid("A saved team needs a supported version, title, goal and distinct members.")
        }
        guard case .object = inputSchema else {
            throw HanlinAgentProfileError.invalid("A team requires an input JSON Schema object.")
        }
        for member in members { try member.validate(ownerAgentID: ownerAgentID) }
        try Self.validateDependencies(effectiveDependencies)
        guard Set(outputMemberIDs).count == outputMemberIDs.count,
              Set(outputMemberIDs).isSubset(of: Set(members.map(\.id))) else {
            throw HanlinAgentProfileError.invalid("Team outputs must reference distinct actual team members.")
        }
    }

    /// Shared by saved definitions and the original ad-hoc delegation coordinator.
    public static func validateDependencies(_ graph: [UUID: [UUID]]) throws {
        let ids = Set(graph.keys)
        guard graph.allSatisfy({ id, dependencies in
            Set(dependencies).count == dependencies.count && !dependencies.contains(id)
                && Set(dependencies).isSubset(of: ids)
        }) else { throw HanlinHostError.invalidArguments }
        var visited = Set<UUID>()
        while visited.count < graph.count {
            let ready = graph.filter { !visited.contains($0.key) && Set($0.value).isSubset(of: visited) }
            guard !ready.isEmpty else { throw HanlinAgentProfileError.invalid("The agent team contains a dependency cycle.") }
            visited.formUnion(ready.keys)
        }
    }

    public func duplicated(id: UUID = UUID(), title: String? = nil) -> Self {
        var copy = self
        var ids: [UUID: UUID] = [:]
        for member in members where ids[member.id] == nil { ids[member.id] = UUID() }
        copy.id = id; copy.revision = 1
        if let title { copy.title = title }
        copy.members = members.map { member in
            var value = member
            value.id = ids[member.id] ?? member.id
            value.dependencies = member.dependencies.map { ids[$0] ?? $0 }
            return value
        }
        copy.outputMemberIDs = outputMemberIDs.map { ids[$0] ?? $0 }
        return copy
    }
}

/// Replay/progress correlation only. The live request retains its separately validated definition.
public struct HanlinAgentTeamRunBinding: Codable, Hashable, Sendable {
    public let invocationID: UUID
    public let teamID: UUID
    public let teamRevision: Int
    public let memberID: UUID
    public init(invocationID: UUID, teamID: UUID, teamRevision: Int, memberID: UUID) {
        self.invocationID = invocationID; self.teamID = teamID
        self.teamRevision = teamRevision; self.memberID = memberID
    }
}
