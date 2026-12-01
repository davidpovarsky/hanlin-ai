import CryptoKit
import Foundation
import HanlinAgentCore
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
                result.append(.init(reference: .init(kind: .tool, sourceID: providerID,
                    capabilityID: toolName(profileID: profile.id, actionID: action.id),
                    revision: String(profile.revision)),
                    title: action.title, summary: action.summary, systemImage: profile.icon))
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

    static func requireCurrent(_ profile: HanlinAgentProfile, context: ModelContext?) throws {
        guard let context,
              let row = try context.fetch(FetchDescriptor<AllModels>()).first(where: { $0.id == profile.id }),
              row.identity == "agent", !row.isDeleted,
              try row.agentProfileSnapshot() == profile else { throw HanlinHostError.staleContext }
    }

    static func presentation(title: String) -> ToolPresentationProfile {
        .init(identity: "hanlin.agents",
            activity: .init(kind: .execute, systemImage: "person.3", runningTitle: title,
                            completedTitle: title, failedTitle: title, visibleArgumentKeys: []),
            result: .init(rendererKind: .modernNative, supportsCard: true), resultDisplayPolicy: .always)
    }

    static func receipt(_ result: HanlinAgentDelegationResult) -> HanlinJSONValue {
        .object([
            "delegationID": .string(result.delegationID.uuidString.lowercased()),
            "agentID": .string(result.profile.id.uuidString.lowercased()),
            "agentRevision": .integer(Int64(result.profile.revision)),
            "sessionID": result.session.map { .string($0.id.uuidString.lowercased()) } ?? .null,
            "runID": result.runID.map { .string($0.uuidString.lowercased()) } ?? .null,
            "outcome": .string(result.outcome.rawValue), "text": .string(result.text),
            "error": result.error.map(HanlinJSONValue.string) ?? .null
        ])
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
              isVisibleInSettings: false, presentationProfile: HanlinAgentAssistantToolExports.presentation(title: action.title))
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
            let results = try await delegate([.init(profile: profile, task: task, role: action.title, parentToolCallID: context.toolCallID)])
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
            summary: "Run configured agents or an authorized dynamic profile with independent models, context and tools.",
            categories: ["Agents"], systemImage: "person.3", sourceAppID: "hanlin.agents",
            sourceAppTitle: "Agents", isVisibleInSettings: false,
            presentationProfile: HanlinAgentAssistantToolExports.presentation(title: "Agent team"))
    }
    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: """
        Run real child agents. Supply saved agent_id or a complete dynamic profile when enabled.
        Each child has an independent model session. Optional id and depends_on are UUIDs.
        Parallel mode respects dependencies; sequential mode adds the preceding child as a dependency.
        Results contain actual session/run identifiers and outcomes. No child is retried automatically.
        """, parameters: NativeToolSchema.object(properties: [
            "mode": NativeToolSchema.string(description: "Scheduling mode", enumValues: ["parallel", "sequential"]),
            "agents": ["type": "array", "minItems": 1, "items": NativeToolSchema.object(properties: [
                "id": ["type": "string", "format": "uuid"],
                "agent_id": ["type": "string", "format": "uuid"],
                "profile": ["type": "object", "additionalProperties": true],
                "task": NativeToolSchema.string(description: "The child's complete task"),
                "role": NativeToolSchema.string(description: "Role in this team"),
                "depends_on": ["type": "array", "items": ["type": "string", "format": "uuid"]]
            ], required: ["task"])]
        ], required: ["agents"]))
    }
    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            guard let session = context.capabilitySession, let parent = session.agentProfile,
                  let delegate = session.delegateAgents,
                  let arguments = try JSONSerialization.jsonObject(with: Data(argumentsJSON.utf8)) as? [String: Any],
                  let items = arguments["agents"] as? [[String: Any]], !items.isEmpty else {
                throw HanlinHostError.invalidArguments
            }
            let mode = arguments["mode"] as? String ?? "parallel"
            guard ["parallel", "sequential"].contains(mode) else { throw HanlinHostError.invalidArguments }
            var requests: [HanlinAgentDelegationRequest] = []
            for item in items {
                guard let task = item["task"] as? String else { throw HanlinHostError.invalidArguments }
                let profile: HanlinAgentProfile
                if let raw = item["agent_id"] as? String, let id = UUID(uuidString: raw),
                   let selected = session.availableAgentProfiles.first(where: { $0.id == id }) {
                    try HanlinAgentAssistantToolExports.requireCurrent(selected, context: context.modelContext)
                    profile = selected
                } else if let value = item["profile"], parent.runtime.allowsDynamicChildren {
                    profile = try .imported(from: JSONSerialization.data(withJSONObject: value))
                } else { throw HanlinHostError.denied }
                let id: UUID
                if let raw = item["id"] as? String {
                    guard let parsed = UUID(uuidString: raw) else { throw HanlinHostError.invalidArguments }
                    id = parsed
                } else { id = UUID() }
                let rawDependencies = item["depends_on"] as? [String] ?? []
                var dependencies = rawDependencies.compactMap(UUID.init(uuidString:))
                guard dependencies.count == rawDependencies.count else { throw HanlinHostError.invalidArguments }
                if mode == "sequential", let previous = requests.last?.id, !dependencies.contains(previous) {
                    dependencies.append(previous)
                }
                requests.append(.init(id: id, profile: profile, task: task, role: item["role"] as? String ?? "",
                                      dependencies: dependencies, parentToolCallID: context.toolCallID))
            }
            let values = try await delegate(requests)
            let payload = HanlinJSONValue.object(["results": .array(values.map(HanlinAgentAssistantToolExports.receipt))])
            let text = String(decoding: try payload.canonicalJSONData(), as: UTF8.self)
            return .init(modelText: text, uiBlocks: values.map {
                .init(type: .card, title: $0.profile.name, body: $0.error ?? $0.text, systemImage: $0.profile.icon)
            }, outcome: HanlinAgentAssistantToolExports.outcome(values),
            isStoreEligible: true, fullResultPayload: text, fullResultMIMEType: "application/json")
        } catch is CancellationError {
            return .init(modelText: "Agent team cancelled.", outcome: .cancelled)
        } catch {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed)
        }
    }
}
