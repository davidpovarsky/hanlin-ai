import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData

/// Projects the original AllModels rows into the existing request tool authority.
/// No model, credential, provider or persistent registry is copied here.
@MainActor
enum HanlinAgentAssistantToolExports {
    static let providerID = "native.app.hanlin.agents"
    static let delegationName = "delegate_agents"

    static func profiles(in context: ModelContext) throws -> [HanlinAgentProfile] {
        try context.fetch(FetchDescriptor<AllModels>()).filter { $0.identity == "agent" }
            .compactMap { try $0.agentProfileSnapshot() }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    static func toolName(profileID: UUID, actionID: String) -> String {
        let identity = profileID.uuidString.lowercased() + ":" + actionID
        return "agent_" + SHA256.hash(data: Data(identity.utf8)).prefix(20).map { String(format: "%02x", $0) }.joined()
    }

    static func descriptors(profiles: [HanlinAgentProfile]) -> [HanlinComposerCapabilityDescriptor] {
        guard !profiles.isEmpty else { return [HanlinAgentWorkspaceTool.descriptor] }
        var result: [HanlinComposerCapabilityDescriptor] = [
            .init(reference: .init(kind: .tool, sourceID: providerID, capabilityID: delegationName),
                  title: "Delegate to agents", summary: "Run independent agents in parallel or by dependencies.",
                  systemImage: "person.3")
        ]
        for profile in profiles {
            for action in profile.toolExports where action.exposure != .disabled {
                var descriptor = HanlinComposerCapabilityDescriptor(reference: .init(kind: .tool, sourceID: providerID,
                    capabilityID: toolName(profileID: profile.id, actionID: action.id),
                    revision: String(profile.revision)),
                    title: action.title, summary: action.summary, systemImage: profile.icon)
                descriptor.presentationIconKey = HanlinToolIdentityKey.agent(profile.id.uuidString.lowercased())
                result.append(descriptor)
            }
        }
        return result + HanlinAgentWorkflowTools.descriptors(profiles: profiles) + [HanlinAgentWorkspaceTool.descriptor]
    }

    static func tools(profiles: [HanlinAgentProfile]) throws -> [NativeTool] {
        guard !profiles.isEmpty else { return [HanlinAgentWorkspaceTool()] }
        var result: [NativeTool] = [HanlinDelegateAgentsTool()]
        for profile in profiles {
            for action in profile.toolExports where action.exposure != .disabled {
                result.append(try HanlinExportedAgentTool(profile: profile, action: action))
            }
        }
        return result + (try HanlinAgentWorkflowTools.tools(profiles: profiles)) + [HanlinAgentWorkspaceTool()]
    }

    private static func currentRow(_ profile: HanlinAgentProfile, context: ModelContext?) throws -> AllModels {
        guard let context else { throw HanlinHostError.staleContext }
        let matches = try context.fetch(FetchDescriptor<AllModels>()).filter { $0.id == profile.id }
        guard matches.count == 1, let row = matches.first,
              row.identity == "agent", !row.isDeleted, row.modelContext === context,
              try row.agentProfileSnapshot() == profile else { throw HanlinHostError.staleContext }
        return row
    }

    static func requireCurrent(_ profile: HanlinAgentProfile, context: ModelContext?) throws {
        _ = try currentRow(profile, context: context)
    }

    /// Resolve a saved reference from the original history while retaining the
    /// request's current-row authority. Historical exports never enter the catalog.
    static func resolveSavedProfile(_ reference: HanlinAgentChildReference,
                                    availableProfiles: [HanlinAgentProfile],
                                    context: ModelContext?) throws -> HanlinAgentProfile {
        let matches = availableProfiles.filter { $0.id == reference.agentID }
        guard matches.count == 1, let current = matches.first, let context else {
            throw HanlinHostError.staleContext
        }
        let row = try currentRow(current, context: context)
        guard let revision = reference.revision, revision != current.revision else { return current }
        let retained = try row.agentVersionHistory().profile(revision: revision, current: current)
        // A second context/import must not leave a cached row granting obsolete
        // authority. Read the existing durable row; do not refresh or rewrite it.
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let durable = try currentRow(current, context: reader)
        guard durable.persistentModelID == row.persistentModelID,
              try durable.agentVersionHistory().profile(revision: revision, current: current) == retained else {
            throw HanlinHostError.staleContext
        }
        return retained
    }

    static func requireSelected(_ profile: HanlinAgentProfile, current: HanlinAgentProfile,
                                context: ModelContext?) throws {
        guard profile.id == current.id,
              try resolveSavedProfile(.init(agentID: profile.id, revision: profile.revision),
                  availableProfiles: [current], context: context) == profile else {
            throw HanlinHostError.staleContext
        }
    }

    static func presentation(title: String, profile: HanlinAgentProfile? = nil) -> ToolPresentationProfile {
        .init(identity: "hanlin.agents",
            activity: .init(kind: .execute, systemImage: profile?.icon ?? "person.3", runningTitle: title,
                            completedTitle: title, failedTitle: title, visibleArgumentKeys: [],
                            presentationIconKey: profile.map { HanlinToolIdentityKey.agent($0.id.uuidString.lowercased()) }),
            result: .init(rendererKind: .modernNative, supportsCard: true), resultDisplayPolicy: .always)
    }

    static func receipt(_ result: HanlinAgentDelegationResult) -> HanlinJSONValue {
        result.receiptPayload
    }

    static func outcome(_ results: [HanlinAgentDelegationResult]) -> NativeToolExecutionOutcome {
        if results.allSatisfy({ $0.outcome == .completed }) { return .succeeded }
        if results.allSatisfy({ $0.outcome == .cancelled }) { return .cancelled }
        return .failed
    }
}

@MainActor
private struct HanlinExportedAgentTool: NativeTool {
    let profile: HanlinAgentProfile
    let action: HanlinAgentToolExport
    let name: String
    private let schema: [String: Any]
    private let inputValidation: HanlinHostSchemaValidation
    private let outputValidation: HanlinHostSchemaValidation?

    init(profile: HanlinAgentProfile, action: HanlinAgentToolExport) throws {
        try profile.validate()
        self.profile = profile; self.action = action
        self.name = HanlinAgentAssistantToolExports.toolName(profileID: profile.id, actionID: action.id)
        let data = try action.inputSchema.canonicalJSONData()
        _ = try HanlinHostSchemaValidation.providerSchema(data)
        guard let schema = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HanlinHostError.invalidArguments
        }
        self.schema = schema
        self.inputValidation = try .init(schemaJSON: data)
        self.outputValidation = try action.outputSchema.map { try .init(schemaJSON: $0.canonicalJSONData()) }
    }

    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: action.title, summary: action.summary, categories: ["Agents"],
              systemImage: profile.icon, sourceAppID: "hanlin.agents", sourceAppTitle: "Agents",
              isVisibleInSettings: false, presentationProfile: HanlinAgentAssistantToolExports.presentation(title: action.title, profile: profile))
    }
    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: action.summary, parameters: schema)
    }
    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            try Task.checkCancellation()
            try inputValidation.validate(argumentsJSON: Data(argumentsJSON.utf8))
            try HanlinAgentAssistantToolExports.requireCurrent(profile, context: context.modelContext)
            guard let session = context.capabilitySession, let delegate = session.delegateAgents else {
                throw HanlinHostError.staleContext
            }
            var task = [action.instructions, "Action: \(action.id)", "Arguments JSON:\n\(argumentsJSON)"]
                .filter { !$0.isEmpty }.joined(separator: "\n\n")
            if let schema = action.outputSchema {
                task += "\n\nReturn only JSON matching this output schema:\n"
                    + String(decoding: try schema.canonicalJSONData(), as: UTF8.self)
            }
            let results = try await delegate([.init(profile: profile, task: task, role: action.title,
                parentToolCallID: context.toolCallID, expectedOutputSchema: action.outputSchema)])
            guard let result = results.first, results.count == 1 else { throw HanlinHostError.invalidRecord }
            if result.outcome == .completed { try outputValidation?.validate(argumentsJSON: Data(result.text.utf8)) }
            let receipt = String(decoding: try HanlinAgentAssistantToolExports.receipt(result).canonicalJSONData(), as: UTF8.self)
            return .init(modelText: result.outcome == .completed ? result.text : receipt,
                         uiBlocks: [.init(type: .card, title: action.title,
                                          body: result.error ?? result.text, systemImage: profile.icon)],
                         outcome: HanlinAgentAssistantToolExports.outcome(results),
                         isStoreEligible: true, fullResultPayload: receipt, fullResultMIMEType: "application/json")
        } catch is CancellationError {
            return .init(modelText: "Agent execution cancelled.", outcome: .cancelled)
        } catch {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed)
        }
    }
}

@MainActor
private struct HanlinDelegateAgentsTool: NativeTool {
    let name = HanlinAgentAssistantToolExports.delegationName
    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: "Delegate to agents",
            summary: "Run configured agents, saved teams or authorized dynamic profiles with independent models, context and tools.",
            categories: ["Agents"], systemImage: "person.3", sourceAppID: "hanlin.agents",
            sourceAppTitle: "Agents", isVisibleInSettings: false,
            presentationProfile: HanlinAgentAssistantToolExports.presentation(title: "Agent team"))
    }
    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: """
        Run real child agents. For ad-hoc work supply agents with saved agent_id or complete dynamic profile when enabled.
        Each child has an independent model session. Optional id and depends_on are UUIDs.
        Parallel mode respects dependencies; sequential mode adds the preceding child as a dependency.
        Use operation=list to discover saved teams and candidate descriptions. To run a saved team, supply
        team_id, expected_revision and inputs. Parent-managed members accept explicit member/agent assignments.
        Manual members require the user/host selection through the SDK; model arguments cannot impersonate it.
        Automatic routing records its actual rule/description match and explicitly configured fallback.
        Results preserve actual session/run IDs, structured output, usage and failures. No automatic child retry.
        """, parameters: NativeToolSchema.object(properties: [
            "operation": NativeToolSchema.string(description: "List saved definitions or run agents/a saved team", enumValues: ["list", "run"]),
            "team_id": ["type": "string", "format": "uuid"],
            "expected_revision": ["type": "integer", "minimum": 1],
            "inputs": ["type": "object", "additionalProperties": true],
            "assignments": ["type": "array", "items": NativeToolSchema.object(properties: [
                "member_id": ["type": "string", "format": "uuid"],
                "agent_id": ["type": "string", "format": "uuid"]
            ], required: ["member_id", "agent_id"])],
            "mode": NativeToolSchema.string(description: "Ad-hoc scheduling mode", enumValues: ["parallel", "sequential"]),
            "agents": ["type": "array", "minItems": 1, "items": NativeToolSchema.object(properties: [
                "id": ["type": "string", "format": "uuid"],
                "agent_id": ["type": "string", "format": "uuid"],
                "profile": ["type": "object", "additionalProperties": true],
                "task": NativeToolSchema.string(description: "The child's complete task"),
                "role": NativeToolSchema.string(description: "Role in this team"),
                "handoff_context": NativeToolSchema.string(description: "Task context as data; conveys no new tool or file permissions"),
                "expected_output_schema": ["type": ["object", "boolean"]],
                "depends_on": ["type": "array", "items": ["type": "string", "format": "uuid"]]
            ], required: ["task"])]
        ], required: []))
    }

    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            guard let session = context.capabilitySession, let parent = session.agentProfile,
                  let delegate = session.delegateAgents, let modelContext = context.modelContext,
                  case .object(let wire) = try HanlinJSONValue.decodeCanonicalJSON(Data(argumentsJSON.utf8), limits: .unbounded) else {
                throw HanlinHostError.invalidArguments
            }
            try session.requireAgentProfile(parent, context: modelContext)
            let operation: String
            if let value = wire["operation"] {
                guard case .string(let text) = value else { throw HanlinHostError.invalidArguments }
                operation = text
            } else { operation = "run" }
            guard ["list", "run"].contains(operation) else { throw HanlinHostError.invalidArguments }
            if operation == "list" {
                guard wire["agents"] == nil, wire["team_id"] == nil else { throw HanlinHostError.invalidArguments }
                let teams = try parent.teams.map { team in
                    try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(team), limits: .unbounded)
                }
                let profiles = session.availableAgentProfiles.map { profile in
                    HanlinJSONValue.object(["id": .string(profile.id.uuidString.lowercased()),
                        "revision": .integer(Int64(profile.revision)), "name": .string(profile.name),
                        "summary": .string(profile.summary), "roles": .array(profile.roles.map(HanlinJSONValue.string)),
                        "model": .object(["provider": .string(profile.model.provider), "modelID": .string(profile.model.modelID)])])
                }
                let payload = HanlinJSONValue.object(["agentID": .string(parent.id.uuidString.lowercased()),
                    "agentRevision": .integer(Int64(parent.revision)), "teams": .array(teams), "agents": .array(profiles)])
                return .init(modelText: String(decoding: try payload.canonicalJSONData(limits: .unbounded), as: UTF8.self))
            }
            if case .string(let rawID)? = wire["team_id"] {
                guard wire["agents"] == nil, wire["mode"] == nil, let id = UUID(uuidString: rawID),
                      case .integer(let revision)? = wire["expected_revision"],
                      let team = parent.teams.first(where: { $0.id == id }), Int64(team.revision) == revision else {
                    throw HanlinHostError.staleContext
                }
                var assignments: [UUID: UUID] = [:]
                if let raw = wire["assignments"] {
                    guard case .array(let items) = raw else { throw HanlinHostError.invalidArguments }
                    for item in items {
                        guard case .object(let value) = item, case .string(let member)? = value["member_id"],
                              case .string(let agent)? = value["agent_id"], let memberID = UUID(uuidString: member),
                              let agentID = UUID(uuidString: agent), assignments.updateValue(agentID, forKey: memberID) == nil else {
                            throw HanlinHostError.invalidArguments
                        }
                    }
                }
                let catalog = HanlinComposerCapabilities.catalog()
                    + HanlinAgentAssistantToolExports.descriptors(profiles: session.availableAgentProfiles)
                let invocation = try HanlinAgentTeamInvocation(definition: team, parentProfile: parent,
                    availableProfiles: session.availableAgentProfiles, inputs: wire["inputs"] ?? .object([:]),
                    assignments: assignments, assignmentSource: session.teamAssignmentSource, parentToolCallID: context.toolCallID,
                    resolveSavedProfile: { try HanlinAgentAssistantToolExports.resolveSavedProfile($0,
                        availableProfiles: session.availableAgentProfiles, context: modelContext) },
                    availability: { try HanlinAgentTeamHostAvailability.snapshot(profile: $0, context: modelContext, catalog: catalog) })
                let values = try await delegate(invocation.requests)
                return try result(values, payload: invocation.receiptPayload(results: values))
            }
            guard wire["team_id"] == nil, wire["expected_revision"] == nil, wire["inputs"] == nil,
                  wire["assignments"] == nil, case .array(let items)? = wire["agents"], !items.isEmpty else {
                throw HanlinHostError.invalidArguments
            }
            let mode: String
            if let value = wire["mode"] {
                guard case .string(let text) = value else { throw HanlinHostError.invalidArguments }
                mode = text
            } else { mode = "parallel" }
            guard ["parallel", "sequential"].contains(mode) else { throw HanlinHostError.invalidArguments }
            var requests: [HanlinAgentDelegationRequest] = []
            for item in items {
                guard case .object(let item) = item, case .string(let task)? = item["task"],
                      (item["agent_id"] != nil) != (item["profile"] != nil) else { throw HanlinHostError.invalidArguments }
                let profile: HanlinAgentProfile
                if case .string(let raw)? = item["agent_id"], let id = UUID(uuidString: raw) {
                    // Only this original parent's saved child declaration can pin a
                    // historical revision. Model arguments never choose history.
                    let references = parent.children.filter { $0.agentID == id }
                    guard references.count <= 1 else { throw HanlinHostError.staleContext }
                    profile = try HanlinAgentAssistantToolExports.resolveSavedProfile(
                        references.first ?? .init(agentID: id),
                        availableProfiles: session.availableAgentProfiles, context: modelContext)
                } else if let value = item["profile"], parent.runtime.allowsDynamicChildren {
                    profile = try .imported(from: value.canonicalJSONData(limits: .unbounded))
                } else { throw HanlinHostError.denied }
                let id: UUID
                if let value = item["id"] {
                    guard case .string(let raw) = value, let parsed = UUID(uuidString: raw) else { throw HanlinHostError.invalidArguments }
                    id = parsed
                } else { id = UUID() }
                var dependencies: [UUID] = []
                if let raw = item["depends_on"] {
                    guard case .array(let values) = raw else { throw HanlinHostError.invalidArguments }
                    dependencies = try values.map { value in
                        guard case .string(let text) = value, let id = UUID(uuidString: text) else { throw HanlinHostError.invalidArguments }
                        return id
                    }
                }
                if mode == "sequential", let previous = requests.last?.id, !dependencies.contains(previous) {
                    dependencies.append(previous)
                }
                var messages: [HanlinAISDKMessage] = []
                if let data = item["handoff_context"] {
                    guard case .string(let text) = data else { throw HanlinHostError.invalidArguments }
                    messages.append(.init(role: .user, text: "Handoff context data:\n" + text))
                }
                let role: String
                if let value = item["role"] {
                    guard case .string(let text) = value else { throw HanlinHostError.invalidArguments }
                    role = text
                } else { role = "" }
                requests.append(.init(id: id, profile: profile, task: task, role: role,
                    context: messages, dependencies: dependencies, parentToolCallID: context.toolCallID,
                    expectedOutputSchema: item["expected_output_schema"]))
            }
            let values = try await delegate(requests)
            let payload = HanlinJSONValue.object(["results": .array(values.map(HanlinAgentAssistantToolExports.receipt))])
            return try result(values, payload: payload)
        } catch is CancellationError {
            return .init(modelText: "Agent team cancelled.", outcome: .cancelled)
        } catch {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed)
        }
    }

    private func result(_ values: [HanlinAgentDelegationResult], payload: HanlinJSONValue) throws -> NativeToolResult {
        let text = String(decoding: try payload.canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return .init(modelText: text, uiBlocks: values.map {
            .init(type: .card, title: $0.profile.name, body: $0.error ?? $0.text, systemImage: $0.profile.icon)
        }, outcome: HanlinAgentAssistantToolExports.outcome(values),
        isStoreEligible: true, fullResultPayload: text, fullResultMIMEType: "application/json")
    }
}
