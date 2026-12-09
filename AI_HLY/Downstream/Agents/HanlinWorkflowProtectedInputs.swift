import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import HanlinScriptExtensions
import SwiftData

/// Uses the original host Keychain mechanism. Only opaque references enter workflow records.
/// The immutable protected payload binds a reference to its host/account/workspace and agent.
@MainActor
final class HanlinWorkflowProtectedInputs {
    private static let marker = "$hanlin.workflow.secret.v1"
    private struct Payload: Codable {
        let version: Int
        let namespace: HanlinConversationNamespace
        let profileID: UUID
        let value: HanlinJSONValue
    }
    private let namespace: HanlinConversationNamespace
    private let profileID: UUID
    private let keychain: HanlinKeychainCredentialStore
    private let requireAuthority: @MainActor () throws -> Void
    private weak var temporaryConversation: ChatRecords?
    private let inputSchema: ((HanlinWorkflowStep) throws -> HanlinJSONValue?)?
    private var references: [Data: HanlinJSONValue] = [:]
    private var knownCredentials = Set<String>()
    private var protectedScalarHashes = Set<Data>()

    init(profileID: UUID, namespace: HanlinConversationNamespace, keychain: HanlinKeychainCredentialStore,
         temporaryConversation: ChatRecords? = nil,
         inputSchema: ((HanlinWorkflowStep) throws -> HanlinJSONValue?)? = nil,
         requireAuthority: @escaping @MainActor () throws -> Void) throws {
        self.profileID = profileID
        self.namespace = try .init(app: namespace.app, account: namespace.account,
            workspace: namespace.workspace, space: profileID.uuidString)
        self.keychain = keychain; self.temporaryConversation = temporaryConversation
        self.inputSchema = inputSchema; self.requireAuthority = requireAuthority
    }

    var policy: HanlinWorkflowValueProtection {
        .init(protectSnapshot: { [self] in try protect($0) }, resolveValue: { [self] in try resolve($0) })
    }

    static func protectProfile(_ value: HanlinAgentProfile, in context: ModelContext?) throws -> HanlinAgentProfile {
        // Without a host container, ordinary profiles remain editable. A secret cannot be
        // silently staged in whichever unrelated SDK host happened to mount most recently.
        guard let context else {
            let data = try JSONEncoder().encode(value)
            let object = try JSONSerialization.jsonObject(with: data)
            guard AgentDiagnosticsRedactor.credentials(in: object).isEmpty else {
                throw HanlinAgentProfileError.invalid("Save protected workflow inputs in the original host context.")
            }
            return value
        }
        let namespace = try HanlinApplicationContextRegistry.configuration(for: context.container)
            .namespace(conversationID: value.id, temporary: false)
        let protection = try HanlinWorkflowProtectedInputs(profileID: value.id, namespace: namespace,
            keychain: HanlinAppProviderCredentials.shared.toolValueStore(in: context), requireAuthority: {})
        return try protection.protect(value)
    }

    func protect(_ profile: HanlinAgentProfile) throws -> HanlinAgentProfile {
        guard profile.id == profileID else { throw HanlinHostError.denied }
        var value = profile
        value.workflows = try profile.workflows.map(protect)
        value.triggers = try profile.triggers.map(protect)
        return value
    }

    func protect(_ trigger: HanlinAgentTriggerDefinition) throws -> HanlinAgentTriggerDefinition {
        var value = trigger
        value.inputs = try protectExpression(trigger.inputs)
        value.task = try trigger.task.map { try protectExpression($0) }
        return value
    }

    func protect(_ delivery: HanlinAgentTriggerDelivery) throws -> HanlinAgentTriggerDelivery {
        guard delivery.profile.id == profileID else { throw HanlinHostError.denied }
        var value = delivery
        value.profile = try protect(delivery.profile)
        value.trigger = try protect(delivery.trigger)
        value.event.payload = try protect(delivery.event.payload)
        let schema = delivery.profile.workflows.first { $0.id == delivery.trigger.workflowID }?.inputSchema
        value.inputs = try protect(delivery.inputs, schema: schema)
        if let task = delivery.task {
            let protected = try protect(.string(task))
            if case .string = protected { value.task = task }
            else { value.protectedTask = protected; value.task = nil }
        }
        value.output = try delivery.output.map { try protect($0) }
        value.error = delivery.error.map(safeError)
        return value
    }

    func protect(_ definition: HanlinAgentWorkflowDefinition) throws -> HanlinAgentWorkflowDefinition {
        var value = definition
        value.defaultInputs = [:]
        for (key, input) in definition.defaultInputs {
            value.defaultInputs[key] = try protect(input, schema: propertySchema(key, in: definition.inputSchema), key: key)
        }
        value.steps = try definition.steps.map(protect)
        value.outputs = [:]
        for (key, output) in definition.outputs { value.outputs[key] = try protectExpression(output, key: key) }
        return value
    }

    private func protect(_ step: HanlinWorkflowStep) throws -> HanlinWorkflowStep {
        var value = step
        let schema = try schema(for: step)
        value.arguments = try protectExpression(step.arguments, schema: schema)
        value.value = try step.value.map { try protectExpression($0, key: step.variable) }
        value.steps = try step.steps.map(protect); value.otherwise = try step.otherwise.map(protect)
        value.onFailure = try step.onFailure.map(protect)
        return value
    }

    func protect(_ run: HanlinAgentWorkflowRun) throws -> HanlinAgentWorkflowRun {
        guard run.profile.id == profileID else { throw HanlinHostError.denied }
        var value = run
        value.profile = try protect(run.profile); value.definition = try protect(run.definition)
        value.inputs = try protect(run.inputs, schema: run.definition.inputSchema)
        value.variables = [:]
        for (key, variable) in run.variables { value.variables[key] = try protect(variable, key: key) }
        value.output = try run.output.map { try protect($0) }
        for (path, checkpoint) in run.checkpoints {
            var protected = checkpoint
            let step = stepForCheckpoint(path, in: run)
            protected.arguments = try checkpoint.arguments.map { try protect($0, schema: step.flatMap { try schema(for: $0) }) }
            protected.value = try checkpoint.value.map { try protect($0) }
            protected.output = try checkpoint.output.map { try protect($0) }
            protected.error = checkpoint.error.map(safeError)
            value.checkpoints[path] = protected
        }
        return value
    }

    private func stepForCheckpoint(_ path: String, in run: HanlinAgentWorkflowRun) -> HanlinWorkflowStep? {
        let components = path.split(separator: "/").map(String.init)
        var steps = run.definition.steps, index = 0
        while index < components.count {
            guard let step = steps.first(where: { $0.id == components[index] }) else { return nil }
            index += 1
            if index == components.count { return step }
            let boundary = components[index]; index += 1
            switch boundary {
            case "then": steps = step.steps
            case "else": steps = step.otherwise
            case "failure": steps = step.onFailure
            case "workflow":
                guard let definition = run.profile.workflows.first(where: { $0.id == step.workflowID }) else { return nil }
                steps = definition.steps
            default:
                guard step.kind == .forEach, Int(boundary) != nil else { return nil }
                steps = step.steps
            }
        }
        return nil
    }

    private func schema(for step: HanlinWorkflowStep) throws -> HanlinJSONValue? {
        if step.kind == .appleAPI, let operation = step.appleOperationID,
           let descriptor = HanlinAppleCapabilityCatalog.descriptor(for: operation) {
            return try HanlinJSONValue.decodeCanonicalJSON(Data(descriptor.requestSchemaJSON.utf8), limits: .unbounded)
        }
        return try inputSchema?(step)
    }

    private func protectExpression(_ expression: HanlinWorkflowValue,
                                   schema: HanlinJSONValue? = nil, key: String? = nil) throws -> HanlinWorkflowValue {
        switch expression {
        case .literal(let value): return .literal(try protect(value, schema: schema, key: key))
        case .object(let members):
            var result: [String: HanlinWorkflowValue] = [:]
            for (name, member) in members { result[name] = try protectExpression(member, schema: propertySchema(name, in: schema), key: name) }
            return .object(result)
        case .array(let values):
            return .array(try values.map { try protectExpression($0, schema: itemSchema(in: schema)) })
        case .template(let text):
            // A constant template is a literal at this boundary. Dynamic templates keep their
            // expression; their resolved value is protected before every durable checkpoint.
            if isSensitive(schema: schema, key: key) {
                if !text.contains("${") { return .literal(try protect(.string(text), schema: schema, key: key)) }
                let scalars = text.unicodeScalars
                if text.hasPrefix("${"), let end = scalars.firstIndex(of: "}"),
                   scalars.index(after: end) == scalars.endIndex, !text.dropFirst(2).contains("${") {
                    return .reference(String(scalars.dropFirst(2).dropLast()))
                }
                throw HanlinAgentProfileError.invalid("Use an input or variable reference for a protected field; keep secret text out of template literals.")
            }
            return expression
        case .reference: return expression
        }
    }

    func protect(_ value: HanlinJSONValue, schema: HanlinJSONValue? = nil, key: String? = nil) throws -> HanlinJSONValue {
        if try reference(in: value, requiringOwner: false) != nil { return value }
        let rawObject = try JSONSerialization.jsonObject(with: value.canonicalJSONData(limits: .unbounded), options: [.fragmentsAllowed])
        knownCredentials.formUnion(AgentDiagnosticsRedactor.credentials(in: rawObject))
        if isSensitive(schema: schema, key: key) {
            collectStrings(value)
            return try stage(value)
        }
        if protectedScalarHashes.contains(Data(SHA256.hash(data: try value.canonicalJSONData(limits: .unbounded)))) {
            return try stage(value)
        }
        switch value {
        case .object(let members):
            return .object(try .init(uniqueMembers: members.map {
                ($0.key, try protect($0.value, schema: propertySchema($0.key, in: schema), key: $0.key))
            }))
        case .array(let values):
            return .array(try values.map { try protect($0, schema: itemSchema(in: schema)) })
        case .string(let text):
            if let masked = AgentDiagnosticsRedactor.redactKnownCredentials(in: text, credentials: knownCredentials) as? String,
               masked != text { return try stage(value) }
            return value
        default: return value
        }
    }

    func resolve(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        try requireAuthority()
        do { return try resolve(value, seen: []) }
        catch let error as HanlinKeychainCredentialStore.Failure {
            throw HanlinWorkflowInputUnavailable(message: error.localizedDescription)
        }
    }

    private func resolve(_ value: HanlinJSONValue, seen: Set<String>) throws -> HanlinJSONValue {
        if let reference = try reference(in: value) {
            guard !seen.contains(reference) else { throw HanlinHostError.invalidRecord }
            let raw: String
            if reference.hasPrefix("hanlin-temporary-workflow:") {
                guard let data = temporaryConversation?.agentTransientWorkflowSecrets[reference],
                      let text = String(data: data, encoding: .utf8) else {
                    throw HanlinWorkflowInputUnavailable(message: "This protected temporary input is unavailable. Supply it again in the original conversation.")
                }
                raw = text
            } else {
                guard HanlinKeychainCredentialStore.isReference(reference),
                      let text = try keychain.resolve(reference, kind: .tool) else {
                    throw HanlinWorkflowInputUnavailable(message: "This protected input is unavailable in the original host Keychain.")
                }
                raw = text
            }
            let payload = try JSONDecoder().decode(Payload.self, from: Data(raw.utf8))
            guard payload.version == 1, payload.namespace == namespace, payload.profileID == profileID else {
                throw HanlinWorkflowInputUnavailable(message: "This protected input is unavailable in the current agent and host context.")
            }
            collectStrings(payload.value)
            references[Data(SHA256.hash(data: try payload.value.canonicalJSONData(limits: .unbounded)))] = value
            return try resolve(payload.value, seen: seen.union([reference]))
        }
        switch value {
        case .object(let members):
            return .object(try .init(uniqueMembers: members.map { ($0.key, try resolve($0.value, seen: seen)) }))
        case .array(let values): return .array(try values.map { try resolve($0, seen: seen) })
        default: return value
        }
    }

    func safeError(_ message: String) -> String {
        let masked = AgentDiagnosticsRedactor.redactKnownCredentials(in: message, credentials: knownCredentials) as? String ?? "<redacted>"
        return AgentDiagnosticsRedactor.sanitize(masked)
    }

    private func stage(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        let bytes = try value.canonicalJSONData(limits: .unbounded)
        let digest = Data(SHA256.hash(data: bytes))
        if let existing = references[digest] { return existing }
        let payload = Payload(version: 1, namespace: namespace, profileID: profileID, value: value)
        let encoded = try JSONEncoder().encode(payload)
        let reference: String
        if let temporaryConversation {
            reference = "hanlin-temporary-workflow:" + UUID().uuidString.lowercased()
            temporaryConversation.agentTransientWorkflowSecrets[reference] = encoded
        } else {
            reference = try keychain.stage(String(decoding: encoded, as: UTF8.self), kind: .tool, previousStoredValue: nil)
        }
        let protected: HanlinJSONValue = .object([Self.marker: .object([
            "reference": .string(reference), "profileID": .string(profileID.uuidString)])])
        references[digest] = protected
        return protected
    }

    private func reference(in value: HanlinJSONValue, requiringOwner: Bool = true) throws -> String? {
        guard case .object(let object) = value, let marker = object[Self.marker] else { return nil }
        guard object.count == 1, case .object(let details) = marker, details.count == 2,
              case .string(let reference)? = details["reference"],
              case .string(let owner)? = details["profileID"], UUID(uuidString: owner) != nil else {
            throw HanlinHostError.denied
        }
        if requiringOwner, UUID(uuidString: owner) != profileID {
            throw HanlinWorkflowInputUnavailable(message: "This protected input belongs to another agent. Supply the input for this agent before running it.")
        }
        return reference
    }

    private func collectStrings(_ value: HanlinJSONValue) {
        switch value {
        case .string(let text): if !text.isEmpty { knownCredentials.insert(text) }
        case .object(let values): for value in values.values { collectStrings(value) }
        case .array(let values): for value in values { collectStrings(value) }
        default:
            if let data = try? value.canonicalJSONData(limits: .unbounded) { protectedScalarHashes.insert(Data(SHA256.hash(data: data))) }
        }
    }
    private func isSensitive(schema: HanlinJSONValue?, key: String?) -> Bool {
        if case .object(let object)? = schema,
           object["writeOnly"] == .bool(true) || object["format"] == .string("password") { return true }
        guard let key else { return false }
        return AgentDiagnosticsRedactor.isSensitiveField(key)
    }
    private func propertySchema(_ key: String, in schema: HanlinJSONValue?) -> HanlinJSONValue? {
        guard case .object(let object)? = schema, case .object(let properties)? = object["properties"] else { return nil }
        return properties[key]
    }
    private func itemSchema(in schema: HanlinJSONValue?) -> HanlinJSONValue? {
        guard case .object(let object)? = schema else { return nil }
        return object["items"]
    }
}
