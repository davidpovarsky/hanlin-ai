import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Draft transformations and entry points to the original AllModels writer.
/// Execution always retains its own pinned definition snapshot.
enum HanlinWorkflowEditing {
    static let kinds: [HanlinWorkflowStep.Kind] = [
        .tool, .appleAPI, .agent, .assign, .branch, .forEach, .workflow, .waitForInput
    ]

    static func upserting(_ draft: HanlinAgentWorkflowDefinition,
                          replacing original: HanlinAgentWorkflowDefinition?,
                          in definitions: [HanlinAgentWorkflowDefinition]) throws -> [HanlinAgentWorkflowDefinition] {
        var candidate = draft
        var result = definitions
        if let original {
            guard candidate.id == original.id,
                  let index = result.firstIndex(where: { $0.id == original.id }),
                  result[index] == original else { throw HanlinAgentProfileError.revisionConflict }
            candidate.revision = original.revision
            if candidate != original {
                guard original.revision < Int.max else {
                    throw HanlinAgentProfileError.invalid(HanlinAgentEditorText.string("The workflow revision cannot be advanced."))
                }
                candidate.revision += 1
            }
            result[index] = candidate
        } else {
            guard !result.contains(where: { $0.id == candidate.id }) else {
                throw HanlinAgentProfileError.revisionConflict
            }
            candidate.revision = 1
            result.append(candidate)
        }
        try validate(result)
        return result
    }

    /// Copy the executable definition only. Runtime inputs, outputs and grants never
    /// become new defaults or current agent configuration.
    static func recordedCopy(of run: HanlinAgentWorkflowRun, for profile: HanlinAgentProfile) throws -> HanlinAgentWorkflowDefinition {
        guard run.profile.id == profile.id else { throw HanlinAgentProfileError.identityMismatch }
        var definition = run.definition.duplicated(title: run.definition.title + " · " + HanlinAgentEditorText.string("Copy"))
        definition.toolExposure = .disabled
        return definition
    }

    @MainActor
    static func saveRecordedCopy(_ draft: HanlinAgentWorkflowDefinition, copyID: UUID,
                                 source: HanlinAgentWorkflowRun, profile expected: HanlinAgentProfile,
                                 row: AllModels, context: ModelContext) throws {
        guard row.modelContext === context, !row.isDeleted, !row.isHidden, row.identity == "agent",
              row.id == expected.id, source.profile.id == expected.id else {
            throw HanlinAgentProfileError.identityMismatch
        }
        guard copyID != source.definition.id, draft.id == copyID,
              try row.agentProfileSnapshot() == expected else { throw HanlinAgentProfileError.revisionConflict }
        var candidate = expected
        candidate.workflows = try upserting(draft, replacing: nil, in: expected.workflows)
        try HanlinAgentEditorPersistence.save(profile: candidate, row: row, base: nil,
            copyBase: nil, copyPosition: 0, cacheMutation: .preserve,
            cachePolicyJSON: nil, copyCachePolicyJSON: nil, context: context)
    }

    static func removing(_ ids: Set<UUID>, from definitions: [HanlinAgentWorkflowDefinition]) throws -> [HanlinAgentWorkflowDefinition] {
        let result = definitions.filter { !ids.contains($0.id) }
        try validate(result)
        return result
    }

    static func validate(_ definitions: [HanlinAgentWorkflowDefinition]) throws {
        // These are the same SDK graph/library and executable schema validators
        // used by the profile writer, not a second interpretation of workflows.
        try HanlinAgentWorkflowDefinition.validateLibrary(definitions)
        for definition in definitions {
            _ = try HanlinHostSchemaValidation(schemaJSON: definition.inputSchema.canonicalJSONData(limits: .unbounded))
        }
    }

    static func step(_ kind: HanlinWorkflowStep.Kind, after previous: String? = nil) -> HanlinWorkflowStep {
        var value = HanlinWorkflowStep(
            id: "step_" + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "_"),
            title: title(kind), kind: kind, dependencies: previous.map { [$0] } ?? [])
        switch kind {
        case .assign:
            value.variable = "value"; value.value = .literal(.null)
        case .forEach:
            value.variable = "item"; value.value = .reference("/inputs/items")
        case .branch:
            value.condition = .exists("/inputs/value")
        case .waitForInput:
            value.variable = "response"
        case .agent:
            value.value = .reference("/inputs/task")
        case .tool, .appleAPI, .workflow:
            break
        }
        return value
    }

    static func title(_ kind: HanlinWorkflowStep.Kind) -> String {
        let key: String
        switch kind {
        case .tool: key = "Call a capability"
        case .appleAPI: key = "Call an Apple API"
        case .agent: key = "Run an agent"
        case .assign: key = "Set a variable"
        case .branch: key = "Condition"
        case .forEach: key = "For each item"
        case .workflow: key = "Run a reusable workflow"
        case .waitForInput: key = "Wait for input"
        }
        return HanlinAgentEditorText.string(key)
    }

    static func symbol(_ kind: HanlinWorkflowStep.Kind) -> String {
        switch kind {
        case .tool: "wrench.and.screwdriver"
        case .appleAPI: "apple.logo"
        case .agent: "person.crop.circle"
        case .assign: "equal.square"
        case .branch: "arrow.triangle.branch"
        case .forEach: "repeat"
        case .workflow: "point.3.connected.trianglepath.dotted"
        case .waitForInput: "text.bubble"
        }
    }

    static func blank() -> HanlinAgentWorkflowDefinition {
        .init(title: HanlinAgentEditorText.string("New workflow"))
    }

    static func conditionExample() -> HanlinAgentWorkflowDefinition {
        .init(title: HanlinAgentEditorText.string("Conditional greeting"),
            inputSchema: .object(["type": .string("object"), "properties": .object([
                "name": .object(["type": .string("string")])
            ])]),
            steps: [.init(id: "greeting", title: HanlinAgentEditorText.string("Condition"), kind: .branch,
                condition: .exists("/inputs/name"),
                steps: [.init(id: "named", kind: .assign, variable: "message",
                    value: .template("Hello " + "$" + "{/inputs/name}"))],
                otherwise: [.init(id: "anonymous", kind: .assign, variable: "message", value: .literal(.string("Hello")))]
            )], outputs: ["message": .reference("/variables/message")])
    }

    static func loopExample() -> HanlinAgentWorkflowDefinition {
        .init(title: HanlinAgentEditorText.string("Process a list"),
            inputSchema: .object(["type": .string("object"), "properties": .object([
                "items": .object(["type": .string("array")])
            ]), "required": .array([.string("items")])]),
            defaultInputs: ["items": .array([])],
            steps: [.init(id: "items", title: HanlinAgentEditorText.string("For each item"), kind: .forEach,
                variable: "item", value: .reference("/inputs/items"),
                steps: [.init(id: "remember", kind: .assign, variable: "lastItem", value: .reference("/variables/item"))])],
            outputs: ["processed": .reference("/steps/items/output")])
    }
}

enum HanlinWorkflowJSON {
    static func value<T: Encodable>(_ value: T) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(value), limits: .unbounded)
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: HanlinJSONValue) throws -> T {
        try JSONDecoder().decode(type, from: value.canonicalJSONData(limits: .unbounded))
    }

    static func display<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func definition(from data: Data) throws -> HanlinAgentWorkflowDefinition {
        let value = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        let definition = try decode(HanlinAgentWorkflowDefinition.self, from: value)
        try definition.validate()
        return definition
    }
}

struct HanlinWorkflowDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ definition: HanlinAgentWorkflowDefinition) throws {
        try definition.validate()
        data = Data(try HanlinWorkflowJSON.display(definition).utf8)
    }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        _ = try HanlinWorkflowJSON.definition(from: bytes)
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Adapts the original JSON field to canonical workflow Codable types. Incomplete
/// or wrong-shaped JSON remains visible and cannot replace the last valid value.
struct HanlinWorkflowCodableField<Value: Codable & Equatable>: View {
    let title: String
    let key: String
    @Binding var value: Value
    let validity: (String, Bool) -> Void
    @State private var json: HanlinJSONValue?
    @State private var shapeError: String?

    init(_ title: String, key: String, value: Binding<Value>,
         validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self._value = value; self.validity = validity
        _json = State(initialValue: try? HanlinWorkflowJSON.value(value.wrappedValue))
    }

    private func update(_ proposed: HanlinJSONValue?) {
        json = proposed
        do {
            guard let proposed else { throw HanlinHostError.invalidArguments }
            let decoded = try HanlinWorkflowJSON.decode(Value.self, from: proposed)
            value = decoded
            shapeError = nil
            validity(key + "-shape", true)
        } catch {
            shapeError = error.localizedDescription
            validity(key + "-shape", false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HanlinAgentJSONField(title, key: key,
                value: Binding(get: { json }, set: update), validity: validity)
            if let shapeError {
                Text(shapeError).font(.caption).foregroundStyle(.red)
                    .accessibilityIdentifier("hanlin-workflow-json-shape-error")
            }
        }
        .onChange(of: value) { _, newValue in
            guard shapeError == nil else { return }
            if let json, let decoded = try? HanlinWorkflowJSON.decode(Value.self, from: json), decoded == newValue { return }
            json = try? HanlinWorkflowJSON.value(newValue)
        }
    }
}
