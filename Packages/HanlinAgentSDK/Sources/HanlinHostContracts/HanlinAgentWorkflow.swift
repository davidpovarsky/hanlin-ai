import Foundation
import HanlinPlatformContracts

/// Pure value expressions; executable code remains in the original host runtime.
public indirect enum HanlinWorkflowValue: Codable, Hashable, Sendable {
    case literal(HanlinJSONValue)
    case reference(String)
    case object([String: HanlinWorkflowValue])
    case array([HanlinWorkflowValue])
    /// Interpolates ${/inputs/name} using RFC 6901 pointers.
    case template(String)
    private enum CodingKeys: String, CodingKey { case kind, value, pointer, members, items, text }
    private enum Kind: String, Codable { case literal, reference, object, array, template }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .literal: self = .literal(try values.decode(HanlinJSONValue.self, forKey: .value))
        case .reference: self = .reference(try values.decode(String.self, forKey: .pointer))
        case .object: self = .object(try values.decode([String: Self].self, forKey: .members))
        case .array: self = .array(try values.decode([Self].self, forKey: .items))
        case .template: self = .template(try values.decode(String.self, forKey: .text))
        }
    }
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .literal(let value): try values.encode(Kind.literal, forKey: .kind); try values.encode(value, forKey: .value)
        case .reference(let pointer): try values.encode(Kind.reference, forKey: .kind); try values.encode(pointer, forKey: .pointer)
        case .object(let members): try values.encode(Kind.object, forKey: .kind); try values.encode(members, forKey: .members)
        case .array(let items): try values.encode(Kind.array, forKey: .kind); try values.encode(items, forKey: .items)
        case .template(let text): try values.encode(Kind.template, forKey: .kind); try values.encode(text, forKey: .text)
        }
    }
    public func resolve(in root: HanlinJSONValue) throws -> HanlinJSONValue {
        switch self {
        case .literal(let value): return value
        case .reference(let pointer): return try Self.lookup(pointer, in: root)
        case .object(let values): return .object(try .init(uniqueMembers: values.map { ($0.key, try $0.value.resolve(in: root)) }))
        case .array(let values): return .array(try values.map { try $0.resolve(in: root) })
        case .template(let text):
            var remaining = text[...], result = ""
            while let start = remaining.range(of: "${") {
                result += remaining[..<start.lowerBound]
                let tail = remaining[start.upperBound...]
                let tailScalars = tail.unicodeScalars
                guard let end = tailScalars.firstIndex(of: "}") else { throw HanlinHostError.invalidArguments }
                let value = try Self.lookup(String(tail[..<end]), in: root)
                if case .string(let string) = value { result += string }
                else { result += String(decoding: try value.canonicalJSONData(), as: UTF8.self) }
                remaining = tail[tailScalars.index(after: end)...]
            }
            result += remaining
            return .string(result)
        }
    }
    public static func lookup(_ pointer: String, in root: HanlinJSONValue) throws -> HanlinJSONValue {
        if pointer.isEmpty { return root }
        let pointerScalars = pointer.unicodeScalars
        guard pointerScalars.first == "/" else { throw HanlinHostError.invalidArguments }
        var value = root
        // Pointer separators are Unicode scalars, even beside combining marks.
        for token in pointerScalars.dropFirst().split(separator: "/", omittingEmptySubsequences: false) {
            let encoded = String(token)
            // RFC 6901 permits only ~0 and ~1 escapes, including in existing member names.
            var scalars = encoded.unicodeScalars.makeIterator()
            while let scalar = scalars.next() {
                if scalar == "~" {
                    guard let escaped = scalars.next(), escaped == "0" || escaped == "1" else {
                        throw HanlinHostError.invalidArguments
                    }
                }
            }
            let key = String(encoded).replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
            switch value {
            case .object(let object):
                guard let member = object[key] else { throw HanlinHostError.invalidArguments }; value = member
            case .array(let array):
                guard let index = Int(key), index >= 0, index < array.count, String(index) == key else { throw HanlinHostError.invalidArguments }
                value = array[index]
            default: throw HanlinHostError.invalidArguments
            }
        }
        return value
    }
}

public indirect enum HanlinWorkflowCondition: Codable, Hashable, Sendable {
    case equals(HanlinWorkflowValue, HanlinWorkflowValue), exists(String)
    case all([HanlinWorkflowCondition]), any([HanlinWorkflowCondition]), not(HanlinWorkflowCondition)
    private enum CodingKeys: String, CodingKey { case kind, left, right, pointer, conditions, condition }
    private enum Kind: String, Codable { case equals, exists, all, any, not }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .equals: self = .equals(try values.decode(HanlinWorkflowValue.self, forKey: .left),
                                     try values.decode(HanlinWorkflowValue.self, forKey: .right))
        case .exists: self = .exists(try values.decode(String.self, forKey: .pointer))
        case .all: self = .all(try values.decode([Self].self, forKey: .conditions))
        case .any: self = .any(try values.decode([Self].self, forKey: .conditions))
        case .not: self = .not(try values.decode(Self.self, forKey: .condition))
        }
    }
    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .equals(let left, let right):
            try values.encode(Kind.equals, forKey: .kind); try values.encode(left, forKey: .left); try values.encode(right, forKey: .right)
        case .exists(let pointer): try values.encode(Kind.exists, forKey: .kind); try values.encode(pointer, forKey: .pointer)
        case .all(let conditions): try values.encode(Kind.all, forKey: .kind); try values.encode(conditions, forKey: .conditions)
        case .any(let conditions): try values.encode(Kind.any, forKey: .kind); try values.encode(conditions, forKey: .conditions)
        case .not(let condition): try values.encode(Kind.not, forKey: .kind); try values.encode(condition, forKey: .condition)
        }
    }
    public func evaluate(in root: HanlinJSONValue) throws -> Bool {
        switch self {
        case .equals(let left, let right): return try left.resolve(in: root) == right.resolve(in: root)
        case .exists(let pointer): return (try? HanlinWorkflowValue.lookup(pointer, in: root)) != nil
        case .all(let conditions):
            for condition in conditions where try !condition.evaluate(in: root) { return false }; return true
        case .any(let conditions):
            for condition in conditions where try condition.evaluate(in: root) { return true }; return false
        case .not(let condition): return try !condition.evaluate(in: root)
        }
    }
}

public struct HanlinWorkflowStep: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case tool, appleAPI, agent, assign, branch, forEach, workflow, waitForInput }
    public var id: String
    public var title: String
    public var kind: Kind
    public var dependencies: [String]
    public var reference: HanlinCapabilityReference?
    public var actionID: String?
    public var agent: HanlinAgentChildReference?
    public var workflowID: UUID?
    public var appleOperationID: String?
    public var arguments: HanlinWorkflowValue
    public var variable: String?
    public var value: HanlinWorkflowValue?
    public var condition: HanlinWorkflowCondition?
    public var steps: [HanlinWorkflowStep]
    public var otherwise: [HanlinWorkflowStep]
    public var onFailure: [HanlinWorkflowStep]
    public init(id: String, title: String = "", kind: Kind, dependencies: [String] = [],
                reference: HanlinCapabilityReference? = nil, actionID: String? = nil,
                agent: HanlinAgentChildReference? = nil, workflowID: UUID? = nil, appleOperationID: String? = nil,
                arguments: HanlinWorkflowValue = .object([:]), variable: String? = nil,
                value: HanlinWorkflowValue? = nil, condition: HanlinWorkflowCondition? = nil,
                steps: [HanlinWorkflowStep] = [], otherwise: [HanlinWorkflowStep] = [], onFailure: [HanlinWorkflowStep] = []) {
        self.id = id; self.title = title; self.kind = kind; self.dependencies = dependencies
        self.reference = reference; self.actionID = actionID; self.agent = agent; self.workflowID = workflowID
        self.appleOperationID = appleOperationID; self.arguments = arguments; self.variable = variable; self.value = value
        self.condition = condition; self.steps = steps; self.otherwise = otherwise; self.onFailure = onFailure
    }
    private enum CodingKeys: String, CodingKey {
        case id, title, kind, dependencies, reference, actionID, agent, workflowID, appleOperationID
        case arguments, variable, value, condition, steps, otherwise, onFailure
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id),
            title: try values.decodeIfPresent(String.self, forKey: .title) ?? "",
            kind: try values.decode(Kind.self, forKey: .kind),
            dependencies: try values.decodeIfPresent([String].self, forKey: .dependencies) ?? [],
            reference: try values.decodeIfPresent(HanlinCapabilityReference.self, forKey: .reference),
            actionID: try values.decodeIfPresent(String.self, forKey: .actionID),
            agent: try values.decodeIfPresent(HanlinAgentChildReference.self, forKey: .agent),
            workflowID: try values.decodeIfPresent(UUID.self, forKey: .workflowID),
            appleOperationID: try values.decodeIfPresent(String.self, forKey: .appleOperationID),
            arguments: try values.decodeIfPresent(HanlinWorkflowValue.self, forKey: .arguments) ?? .object([:]),
            variable: try values.decodeIfPresent(String.self, forKey: .variable),
            value: try values.decodeIfPresent(HanlinWorkflowValue.self, forKey: .value),
            condition: try values.decodeIfPresent(HanlinWorkflowCondition.self, forKey: .condition),
            steps: try values.decodeIfPresent([Self].self, forKey: .steps) ?? [],
            otherwise: try values.decodeIfPresent([Self].self, forKey: .otherwise) ?? [],
            onFailure: try values.decodeIfPresent([Self].self, forKey: .onFailure) ?? [])
    }
    public static func validateGraph(_ steps: [Self]) throws {
        let ids = Set(steps.map(\.id))
        guard ids.count == steps.count, steps.allSatisfy({
            !$0.id.isEmpty && !$0.id.contains("/") && !$0.id.contains("~")
                && Set($0.dependencies).isSubset(of: ids) && !$0.dependencies.contains($0.id)
        }) else { throw HanlinAgentProfileError.invalid("Workflow step IDs and dependencies must be unique and valid.") }
        var visited = Set<String>()
        while visited.count < steps.count {
            let ready = steps.filter { !visited.contains($0.id) && Set($0.dependencies).isSubset(of: visited) }
            guard !ready.isEmpty else { throw HanlinAgentProfileError.invalid("Workflow dependencies contain a cycle.") }
            visited.formUnion(ready.map(\.id))
        }
        for step in steps {
            switch step.kind {
            case .tool: guard step.reference != nil else { throw HanlinHostError.invalidArguments }
            case .appleAPI: guard step.appleOperationID?.isEmpty == false else { throw HanlinHostError.invalidArguments }
            case .agent: guard step.agent != nil, step.value != nil else { throw HanlinHostError.invalidArguments }
            case .assign, .forEach: guard step.variable?.isEmpty == false, step.value != nil else { throw HanlinHostError.invalidArguments }
            case .branch: guard step.condition != nil else { throw HanlinHostError.invalidArguments }
            case .workflow: guard step.workflowID != nil else { throw HanlinHostError.invalidArguments }
            case .waitForInput: guard step.variable?.isEmpty == false else { throw HanlinHostError.invalidArguments }
            }
            try validateGraph(step.steps); try validateGraph(step.otherwise); try validateGraph(step.onFailure)
        }
    }
}

public struct HanlinAgentWorkflowDefinition: Codable, Hashable, Sendable, Identifiable {
    public var schemaVersion: Int
    public var id: UUID
    public var revision: Int
    public var title: String
    public var summary: String
    public var inputSchema: HanlinJSONValue
    public var defaultInputs: [String: HanlinJSONValue]
    public var steps: [HanlinWorkflowStep]
    public var outputs: [String: HanlinWorkflowValue]
    public var toolExposure: HanlinAgentToolExposure
    /// nil uses available host capacity; a bound is chosen by the user.
    public var maximumParallelSteps: Int?
    public init(id: UUID = UUID(), revision: Int = 1, title: String, summary: String = "",
                inputSchema: HanlinJSONValue = .object(["type": .string("object")]),
                defaultInputs: [String: HanlinJSONValue] = [:], steps: [HanlinWorkflowStep] = [],
                outputs: [String: HanlinWorkflowValue] = [:], toolExposure: HanlinAgentToolExposure = .disabled,
                maximumParallelSteps: Int? = nil) {
        schemaVersion = 1; self.id = id; self.revision = revision; self.title = title; self.summary = summary
        self.inputSchema = inputSchema; self.defaultInputs = defaultInputs; self.steps = steps; self.outputs = outputs
        self.toolExposure = toolExposure; self.maximumParallelSteps = maximumParallelSteps
    }
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, revision, title, summary, inputSchema, defaultInputs, steps
        case outputs, toolExposure, maximumParallelSteps
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            revision: try values.decodeIfPresent(Int.self, forKey: .revision) ?? 1,
            title: try values.decode(String.self, forKey: .title),
            summary: try values.decodeIfPresent(String.self, forKey: .summary) ?? "",
            inputSchema: try values.decodeIfPresent(HanlinJSONValue.self, forKey: .inputSchema) ?? .object(["type": .string("object")]),
            defaultInputs: try values.decodeIfPresent([String: HanlinJSONValue].self, forKey: .defaultInputs) ?? [:],
            steps: try values.decodeIfPresent([HanlinWorkflowStep].self, forKey: .steps) ?? [],
            outputs: try values.decodeIfPresent([String: HanlinWorkflowValue].self, forKey: .outputs) ?? [:],
            toolExposure: try values.decodeIfPresent(HanlinAgentToolExposure.self, forKey: .toolExposure) ?? .disabled,
            maximumParallelSteps: try values.decodeIfPresent(Int.self, forKey: .maximumParallelSteps))
        schemaVersion = try values.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
    }
    public func validate() throws {
        guard schemaVersion == 1, revision > 0, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              maximumParallelSteps.map({ $0 > 0 }) ?? true, case .object = inputSchema else {
            throw HanlinAgentProfileError.invalid("The workflow definition, schema or configured parallelism is invalid.")
        }
        try HanlinWorkflowStep.validateGraph(steps)
    }
    public static func validateLibrary(_ definitions: [Self]) throws {
        guard Set(definitions.map(\.id)).count == definitions.count else { throw HanlinHostError.invalidArguments }
        for definition in definitions { try definition.validate() }
        let library = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
        func references(_ steps: [HanlinWorkflowStep]) -> Set<UUID> {
            Set(steps.compactMap(\.workflowID)).union(steps.reduce(into: Set<UUID>()) { result, step in
                result.formUnion(references(step.steps + step.otherwise + step.onFailure))
            })
        }
        var complete = Set<UUID>(), active = Set<UUID>()
        func visit(_ id: UUID) throws {
            if complete.contains(id) { return }
            guard !active.contains(id), let definition = library[id] else {
                throw HanlinAgentProfileError.invalid("A reusable workflow is missing or contains a recursive cycle.")
            }
            active.insert(id)
            for reference in references(definition.steps) { try visit(reference) }
            active.remove(id); complete.insert(id)
        }
        for definition in definitions { try visit(definition.id) }
    }

    public func duplicated(id: UUID = UUID(), title: String? = nil) -> Self {
        var value = self; value.id = id; value.revision = 1
        if let title { value.title = title }; return value
    }
}

public struct HanlinWorkflowExecutionReceipt: Codable, Hashable, Sendable {
    public var invocationID: UUID
    public var sessionID: UUID?
    public var runID: UUID?
    public var reference: String?
    public var effectState: HanlinHostEffectState
    public init(invocationID: UUID, sessionID: UUID? = nil, runID: UUID? = nil, reference: String? = nil,
                effectState: HanlinHostEffectState = .confirmedNoEffect) {
        self.invocationID = invocationID; self.sessionID = sessionID; self.runID = runID
        self.reference = reference; self.effectState = effectState
    }
}

public struct HanlinWorkflowStepCheckpoint: Codable, Hashable, Sendable {
    public enum State: String, Codable, Sendable { case pending, running, completed, failed, skipped, waiting, uncertain }
    public var path: String
    public var invocationID: UUID
    public var state: State
    public var output: HanlinJSONValue?
    public var arguments: HanlinJSONValue?
    public var value: HanlinJSONValue?
    public var receipt: HanlinWorkflowExecutionReceipt?
    public var error: String?
    public var startedAt: Date?
    public var finishedAt: Date?
    public init(path: String, invocationID: UUID = UUID(), state: State = .pending,
                output: HanlinJSONValue? = nil, arguments: HanlinJSONValue? = nil, value: HanlinJSONValue? = nil,
                receipt: HanlinWorkflowExecutionReceipt? = nil, error: String? = nil,
                startedAt: Date? = nil, finishedAt: Date? = nil) {
        self.path = path; self.invocationID = invocationID; self.state = state; self.output = output; self.arguments = arguments; self.value = value
        self.receipt = receipt; self.error = error; self.startedAt = startedAt; self.finishedAt = finishedAt
    }
}

public struct HanlinAgentWorkflowRun: Codable, Hashable, Sendable, Identifiable {
    public enum State: String, Codable, Sendable { case queued, running, pauseRequested, paused, awaitingInput, completed, failed, cancelled, needsReconciliation }
    public var id: UUID
    public var definition: HanlinAgentWorkflowDefinition
    public var profile: HanlinAgentProfile
    public var parentSession: HanlinHostSession
    public var parentRunID: UUID
    public var inputs: HanlinJSONValue
    public var variables: [String: HanlinJSONValue]
    public var checkpoints: [String: HanlinWorkflowStepCheckpoint]
    public var state: State
    public var output: HanlinJSONValue?
    public var createdAt: Date
    public var updatedAt: Date
    public init(id: UUID = UUID(), definition: HanlinAgentWorkflowDefinition, profile: HanlinAgentProfile,
                parentSession: HanlinHostSession, parentRunID: UUID, inputs: HanlinJSONValue) {
        self.id = id; self.definition = definition; self.profile = profile
        self.parentSession = parentSession; self.parentRunID = parentRunID; self.inputs = inputs
        variables = [:]; checkpoints = [:]; state = .queued; output = nil; createdAt = .now; updatedAt = .now
    }
    public func validate() throws {
        try definition.validate(); try profile.validate()
        try HanlinAgentWorkflowDefinition.validateLibrary(profile.workflows.filter { $0.id != definition.id } + [definition])
        guard checkpoints.allSatisfy({ key, checkpoint in key == checkpoint.path }) else { throw HanlinHostError.invalidRecord }
        for checkpoint in checkpoints.values {
            if let receipt = checkpoint.receipt, receipt.invocationID != checkpoint.invocationID { throw HanlinHostError.invalidRecord }
            if checkpoint.state == .completed, checkpoint.receipt?.effectState == .uncertain { throw HanlinHostError.invalidRecord }
        }
    }
}


public enum HanlinWorkflowJournalEvent: Codable, Hashable, Sendable {
    case checkpoint(HanlinWorkflowStepCheckpoint)
    case state(HanlinAgentWorkflowRun.State)
    case variables([String: HanlinJSONValue])
    case inputs(HanlinJSONValue)
}

/// A native API acknowledgment stored by the original host after a real invocation.
/// It carries evidence only; loading it never authorizes another call.
public struct HanlinWorkflowHostReceipt: Codable, Hashable, Sendable {
    public let invocationID: UUID
    public let operationID: String
    public let session: HanlinHostSession
    public let runID: UUID
    public let output: HanlinJSONValue
    public let effectState: HanlinHostEffectState
    public let completedAt: Date
    public init(invocationID: UUID, operationID: String, session: HanlinHostSession, runID: UUID,
                output: HanlinJSONValue, effectState: HanlinHostEffectState, completedAt: Date = .now) {
        self.invocationID = invocationID; self.operationID = operationID; self.session = session; self.runID = runID
        self.output = output; self.effectState = effectState; self.completedAt = completedAt
    }
}
