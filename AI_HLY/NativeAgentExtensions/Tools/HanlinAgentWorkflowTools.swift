import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts

public struct HanlinAgentWorkflowCommand: Codable, Sendable {
    public enum Operation: String, Codable, Sendable {
        case list, show, save, delete, duplicate, run, runs, status, pause, resume, cancel, intervene, retry, reconcile
    }
    public var operation: Operation
    public var workflowID: UUID?
    public var runID: UUID?
    public var definition: HanlinAgentWorkflowDefinition?
    public var inputs: HanlinJSONValue?
    public var variables: [String: HanlinJSONValue]?
    public var checkpointPath: String?
    public var expectedRevision: Int?
    public init(operation: Operation, workflowID: UUID? = nil, runID: UUID? = nil,
         definition: HanlinAgentWorkflowDefinition? = nil, inputs: HanlinJSONValue? = nil,
         variables: [String: HanlinJSONValue]? = nil, checkpointPath: String? = nil, expectedRevision: Int? = nil) {
        self.operation = operation; self.workflowID = workflowID; self.runID = runID; self.definition = definition
        self.inputs = inputs; self.variables = variables; self.checkpointPath = checkpointPath
        self.expectedRevision = expectedRevision
    }
}

/// Request projections use the same canonical tool authority as every other native tool.
@MainActor
enum HanlinAgentWorkflowTools {
    static let managementName = "agent_workflows"
    static func toolName(profileID: UUID, workflowID: UUID) -> String {
        HanlinAgentAssistantToolExports.toolName(profileID: profileID, actionID: "workflow:" + workflowID.uuidString.lowercased())
    }
    static func descriptors(profiles: [HanlinAgentProfile]) -> [HanlinComposerCapabilityDescriptor] {
        guard !profiles.isEmpty else { return [] }
        var values: [HanlinComposerCapabilityDescriptor] = [.init(reference: .init(kind: .tool,
            sourceID: HanlinAgentAssistantToolExports.providerID, capabilityID: managementName),
            title: "Agent workflows", summary: "Save, run, inspect and resume durable workflows.", systemImage: "point.3.connected.trianglepath.dotted")]
        for profile in profiles {
            for workflow in profile.workflows where workflow.toolExposure != .disabled {
                values.append(.init(reference: .init(kind: .tool, sourceID: HanlinAgentAssistantToolExports.providerID,
                    capabilityID: toolName(profileID: profile.id, workflowID: workflow.id),
                    revision: String(profile.revision)), title: workflow.title, summary: workflow.summary,
                    systemImage: "point.3.connected.trianglepath.dotted"))
            }
        }
        return values
    }
    static func tools(profiles: [HanlinAgentProfile]) throws -> [NativeTool] {
        guard !profiles.isEmpty else { return [] }
        var values: [NativeTool] = [HanlinManageWorkflowsTool()]
        for profile in profiles {
            for workflow in profile.workflows where workflow.toolExposure != .disabled {
                values.append(try HanlinExportedWorkflowTool(profile: profile, workflow: workflow))
            }
        }
        return values
    }
    static func json<T: Encodable>(_ value: T) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(value), limits: .unbounded)
    }

    /// Provider arguments use plain JSON; persisted commands keep the original
    /// tagged HanlinJSONValue codec. Adapt only declared JSON-valued fields.
    static func command(argumentsJSON: String) throws -> HanlinAgentWorkflowCommand {
        let raw = try HanlinJSONValue.decodeCanonicalJSON(Data(argumentsJSON.utf8), limits: .unbounded)
        var object = try wireObject(raw)
        if let inputs = object["inputs"] {
            _ = try wireObject(inputs)
            object["inputs"] = try json(inputs)
        }
        if let variables = object["variables"] {
            object["variables"] = .object(try wireObject(variables).mapValues { try json($0) })
        }
        if let definition = object["definition"] {
            object["definition"] = try wireDefinition(definition)
        }
        return try JSONDecoder().decode(HanlinAgentWorkflowCommand.self,
            from: HanlinJSONValue.object(object).canonicalJSONData(limits: .unbounded))
    }

    private static func wireObject(_ value: HanlinJSONValue) throws -> HanlinObject<HanlinJSONValue> {
        guard case .object(let object) = value else { throw HanlinHostError.invalidArguments }
        return object
    }

    private static func wireArray(_ value: HanlinJSONValue,
                                  transform: (HanlinJSONValue) throws -> HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .array(let items) = value else { throw HanlinHostError.invalidArguments }
        return .array(try items.map(transform))
    }

    private static func wireDefinition(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        var object = try wireObject(value)
        if let schema = object["inputSchema"], schema != .null { object["inputSchema"] = try json(schema) }
        if let defaults = object["defaultInputs"], defaults != .null {
            object["defaultInputs"] = .object(try wireObject(defaults).mapValues { try json($0) })
        }
        if let steps = object["steps"], steps != .null { object["steps"] = try wireArray(steps, transform: wireStep) }
        if let outputs = object["outputs"], outputs != .null {
            object["outputs"] = .object(try wireObject(outputs).mapValues(wireValue))
        }
        return .object(object)
    }

    private static func wireStep(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        var object = try wireObject(value)
        for key in ["arguments", "value"] {
            if let expression = object[key], expression != .null { object[key] = try wireValue(expression) }
        }
        if let condition = object["condition"], condition != .null { object["condition"] = try wireCondition(condition) }
        for key in ["steps", "otherwise", "onFailure"] {
            if let steps = object[key], steps != .null { object[key] = try wireArray(steps, transform: wireStep) }
        }
        return .object(object)
    }

    private static func wireValue(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        var object = try wireObject(value)
        guard case .string(let kind)? = object["kind"] else { return .object(object) }
        switch kind {
        case "literal":
            // Even objects with "type"/"value" keys are literal public JSON.
            if let literal = object["value"] { object["value"] = try json(literal) }
        case "object":
            if let members = object["members"] {
                object["members"] = .object(try wireObject(members).mapValues(wireValue))
            }
        case "array":
            if let items = object["items"] { object["items"] = try wireArray(items, transform: wireValue) }
        default: break
        }
        return .object(object)
    }

    private static func wireCondition(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        var object = try wireObject(value)
        guard case .string(let kind)? = object["kind"] else { return .object(object) }
        switch kind {
        case "equals":
            for key in ["left", "right"] {
                if let expression = object[key] { object[key] = try wireValue(expression) }
            }
        case "all", "any":
            if let conditions = object["conditions"] {
                object["conditions"] = try wireArray(conditions, transform: wireCondition)
            }
        case "not":
            if let condition = object["condition"] { object["condition"] = try wireCondition(condition) }
        default: break
        }
        return .object(object)
    }

    static func result(_ value: HanlinJSONValue, title: String) throws -> NativeToolResult {
        let text = String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return .init(modelText: text, uiBlocks: [.init(type: .card, title: title, body: text,
            systemImage: "point.3.connected.trianglepath.dotted")], outcome: .succeeded,
            isStoreEligible: true, fullResultPayload: text, fullResultMIMEType: "application/json")
    }
}

@MainActor
private struct HanlinManageWorkflowsTool: NativeTool {
    let name = HanlinAgentWorkflowTools.managementName
    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: "Agent workflows",
            summary: "Versioned workflow definitions and actual run checkpoints in the existing agent workspace.",
            categories: ["Agents"], systemImage: "point.3.connected.trianglepath.dotted",
            sourceAppID: "hanlin.agents", sourceAppTitle: "Agents", isVisibleInSettings: false,
            presentationProfile: HanlinAgentAssistantToolExports.presentation(title: "Agent workflow"))
    }
    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: """
        Manage the selected agent's durable workflows. Save uses the original versioned agent profile.
        Definitions have title, typed inputSchema, defaultInputs, steps, outputs and optional maximumParallelSteps.
        Step kinds: tool, appleAPI, agent, assign, branch, forEach, workflow, waitForInput.
        A tool step selects reference:{kind:"tool",sourceID,capabilityID}, optional actionID, and arguments.
        Value expressions: {kind:"literal",value:...}, {kind:"reference",pointer:"/inputs/name"},
        {kind:"object",members:{...}}, {kind:"array",items:[...]}, {kind:"template",text:"..."}.
        Conditions: equals(left,right), exists(pointer), all/any(conditions), not(condition), using a kind field.
        Use dependencies for joins and ordering. Omitted parallelism uses available host capacity.
        Agent steps contain agent:{agentID,revision,role,instructions} and value resolving to a task string.
        Run returns an actual runID. Resume never repeats an uncertain write.
        Reconcile reads original host receipts; it does not accept a caller-claimed success.
        Retry is explicit and only valid after a confirmed no-effect failure.
        Pause takes effect at a step boundary; intervene changes variables for subsequent steps.
        While paused or awaitingInput, intervene can also provide an inputs object patch to replace
        missing protected inputs. Completed/running/uncertain steps are preserved and never replayed.
        """, parameters: NativeToolSchema.object(properties: [
            "operation": NativeToolSchema.string(description: "Operation", enumValues: [
                "list","show","save","delete","duplicate","run","runs","status","pause","resume","cancel","intervene","retry","reconcile"]),
            "workflowID": ["type": "string", "format": "uuid"],
            "runID": ["type": "string", "format": "uuid"],
            "definition": ["type": "object", "additionalProperties": true],
            "inputs": ["type": "object", "additionalProperties": true],
            "variables": ["type": "object", "additionalProperties": true],
            "checkpointPath": ["type": "string"],
            "expectedRevision": ["type": "integer", "minimum": 1]
        ], required: ["operation"]))
    }
    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            guard let operation = context.capabilitySession?.workflowOperation else { throw HanlinHostError.staleContext }
            let command = try HanlinAgentWorkflowTools.command(argumentsJSON: argumentsJSON)
            let value = try await operation(command, nil, context.toolCallID)
            return try HanlinAgentWorkflowTools.result(value, title: "Agent workflow")
        } catch let error as HanlinWorkflowInputUnavailable {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .rejectedByAvailability)
        } catch is CancellationError { return .init(modelText: "Workflow cancelled.", outcome: .cancelled) }
        catch { return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed) }
    }
}

@MainActor
private struct HanlinExportedWorkflowTool: NativeTool {
    let profile: HanlinAgentProfile
    let workflow: HanlinAgentWorkflowDefinition
    let schema: [String: Any]
    let validator: HanlinHostSchemaValidation
    var name: String { HanlinAgentWorkflowTools.toolName(profileID: profile.id, workflowID: workflow.id) }
    init(profile: HanlinAgentProfile, workflow: HanlinAgentWorkflowDefinition) throws {
        self.profile = profile; self.workflow = workflow
        let data = try workflow.inputSchema.canonicalJSONData()
        guard let schema = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw HanlinHostError.invalidArguments }
        self.schema = schema; self.validator = try .init(schemaJSON: data)
    }
    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: workflow.title, summary: workflow.summary, categories: ["Agents"],
            systemImage: "point.3.connected.trianglepath.dotted", sourceAppID: "hanlin.agents",
            sourceAppTitle: "Agents", isVisibleInSettings: false,
            presentationProfile: HanlinAgentAssistantToolExports.presentation(title: workflow.title))
    }
    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(name: name, description: workflow.summary, parameters: schema)
    }
    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        do {
            try validator.validate(argumentsJSON: Data(argumentsJSON.utf8))
            try HanlinAgentAssistantToolExports.requireCurrent(profile, context: context.modelContext)
            guard let operation = context.capabilitySession?.workflowOperation else { throw HanlinHostError.staleContext }
            let inputs = try HanlinJSONValue.decodeCanonicalJSON(Data(argumentsJSON.utf8), limits: .unbounded)
            let value = try await operation(.init(operation: .run, workflowID: workflow.id, inputs: inputs), profile, context.toolCallID)
            return try HanlinAgentWorkflowTools.result(value, title: workflow.title)
        } catch let error as HanlinWorkflowInputUnavailable {
            return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .rejectedByAvailability)
        } catch is CancellationError { return .init(modelText: "Workflow cancelled.", outcome: .cancelled) }
        catch { return .init(modelText: error.localizedDescription, userText: error.localizedDescription, outcome: .failed) }
    }
}
