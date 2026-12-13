import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Preservation-oriented editing of the original workflow interface. This is
/// not a schema validator: Definition/HostSchema retain validation and saving.
enum HanlinWorkflowInterfaceEditing {
    struct Snapshot: Codable {
        let workflowID: UUID
        let revision: Int
        var inputSchema: HanlinJSONValue
        var defaultInputs: [String: HanlinJSONValue]
        var outputs: [String: HanlinWorkflowValue]

        init(_ workflow: HanlinAgentWorkflowDefinition) {
            workflowID = workflow.id
            revision = workflow.revision
            inputSchema = workflow.inputSchema
            defaultInputs = workflow.defaultInputs
            outputs = workflow.outputs
        }
    }

    struct Property: Codable {
        var name: String
        var schema: HanlinJSONValue
        /// nil means the existing required keyword is not a string array.
        var required: Bool?
        /// nil is absent; .some(.null) is an explicitly supplied null.
        var defaultInput: HanlinJSONValue?
    }

    struct NamedJSON: Identifiable {
        let name: String
        let value: HanlinJSONValue
        var id: Data { Data(name.utf8) }
    }

    enum EditError: Error, Equatable {
        case changedValue, duplicateName, unsupportedSchema, unsupportedRequired, invalidJSON
    }

    enum JSONKind: String, CaseIterable {
        case text = "Text", number = "Number", boolean = "Boolean", null = "Null"
        case object = "Object", array = "List"

        init(_ value: HanlinJSONValue) {
            switch value {
            case .string: self = .text
            case .integer, .number: self = .number
            case .bool: self = .boolean
            case .null: self = .null
            case .object: self = .object
            case .array: self = .array
            }
        }

        var initialValue: HanlinJSONValue {
            switch self {
            case .text: .string("")
            case .number: .integer(0)
            case .boolean: .bool(false)
            case .null: .null
            case .object: .object([:])
            case .array: .array([])
            }
        }
    }

    enum PropertyType: String, CaseIterable {
        case unchanged = "Keep current type", any = "Any type"
        case string = "Text", number = "Number", integer = "Integer"
        case boolean = "Boolean", object = "Object", array = "List", null = "Null"

        var schemaType: String? {
            switch self {
            case .unchanged, .any: nil
            case .string: "string"
            case .number: "number"
            case .integer: "integer"
            case .boolean: "boolean"
            case .object: "object"
            case .array: "array"
            case .null: "null"
            }
        }

        init(_ schema: HanlinJSONValue) {
            guard case .object(let object) = schema else { self = .unchanged; return }
            guard let type = object["type"] else { self = .any; return }
            if case .string(let name) = type,
               let known = Self.allCases.first(where: { $0.schemaType == name }) {
                self = known
            } else { self = .unchanged }
        }
    }

    static func sameKey(_ left: String, _ right: String) -> Bool {
        left.utf8.elementsEqual(right.utf8)
    }

    /// Original Codable preserves integer/binary64 distinctions and UTF-8
    /// strings. Swift String equality alone would accept NFC/NFD stale edits.
    static func bytes<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    static func equal<Value: Encodable>(_ left: Value, _ right: Value) throws -> Bool {
        try bytes(left) == bytes(right)
    }

    static func committing(_ candidate: Snapshot, expected: Snapshot, current: Snapshot) throws -> Snapshot {
        guard candidate.workflowID == expected.workflowID, candidate.revision == expected.revision,
              try equal(current, expected) else { throw EditError.changedValue }
        // Serialization is the original contract's structural/numeric check.
        // Actual JSON Schema and workflow validation still happen at Save.
        _ = try bytes(candidate)
        return candidate
    }

    static func committing(_ candidate: HanlinJSONValue, expected: HanlinJSONValue,
                           current: HanlinJSONValue) throws -> HanlinJSONValue {
        guard try equal(current, expected) else { throw EditError.changedValue }
        _ = try candidate.canonicalJSONData(limits: .unbounded)
        return candidate
    }

    static func jsonText(_ value: HanlinJSONValue) throws -> String {
        String(decoding: try value.canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    static func json(from text: String) throws -> HanlinJSONValue {
        do { return try HanlinJSONValue.decodeCanonicalJSON(Data(text.utf8), limits: .unbounded) }
        catch { throw EditError.invalidJSON }
    }

    static func properties(in schema: HanlinJSONValue) -> HanlinObject<HanlinJSONValue>? {
        guard case .object(let object) = schema else { return nil }
        if let type = object["type"] {
            guard case .string("object") = type else { return nil }
        }
        guard let value = object["properties"] else { return [:] }
        guard case .object(let properties) = value else { return nil }
        return properties
    }

    static func requiredNames(in schema: HanlinJSONValue) -> [String]? {
        guard case .object(let object) = schema else { return nil }
        guard let value = object["required"] else { return [] }
        guard case .array(let items) = value else { return nil }
        var names: [String] = []
        for item in items {
            guard case .string(let name) = item else { return nil }
            names.append(name)
        }
        return names
    }

    static func newProperty(named name: String, in schema: HanlinJSONValue) -> Property {
        .init(name: name, schema: .object(["type": .string("string")]),
              required: requiredNames(in: schema).map { names in names.contains { sameKey($0, name) } }, defaultInput: nil)
    }


    static func property(named name: String, in snapshot: Snapshot) -> Property? {
        guard let schema = properties(in: snapshot.inputSchema)?[name] else { return nil }
        return Property(name: name, schema: schema,
            required: requiredNames(in: snapshot.inputSchema).map { names in
                names.contains { sameKey($0, name) }
            }, defaultInput: exactValue(name, in: snapshot.defaultInputs))
    }

    static func applying(_ candidate: Property, replacing baseline: Property?,
                         in source: Snapshot) throws -> Snapshot {
        guard var members = properties(in: source.inputSchema),
              case .object(var root) = source.inputSchema else { throw EditError.unsupportedSchema }
        if let baseline {
            guard let current = property(named: baseline.name, in: source),
                  try equal(current, baseline) else { throw EditError.changedValue }
            if try equal(candidate, baseline) { return source }
        }
        let renamed = baseline.map { !sameKey($0.name, candidate.name) } ?? true
        if renamed, members.containsKey(candidate.name) { throw EditError.duplicateName }
        if renamed {
            try ensureDefaultDestination(candidate.name, replacing: baseline?.name, in: source.defaultInputs)
            if baseline != nil, requiredNames(in: source.inputSchema) == nil {
                throw EditError.unsupportedRequired
            }
        }
        var result = source
        if let baseline { members[baseline.name] = nil }
        members[candidate.name] = candidate.schema
        root["properties"] = .object(members)

        let oldDefault = baseline?.defaultInput
        let defaultChanged = try !equal(oldDefault, candidate.defaultInput)
        if renamed || defaultChanged {
            try ensureDefaultDestination(candidate.name, replacing: baseline?.name, in: source.defaultInputs)
            if let oldName = baseline?.name, exactValue(oldName, in: result.defaultInputs) != nil {
                result.defaultInputs.removeValue(forKey: oldName)
            }
            if let value = candidate.defaultInput { result.defaultInputs[candidate.name] = value }
        }

        if var required = requiredNames(in: source.inputSchema) {
            let originalRequired = required
            if let old = baseline?.name, renamed {
                required = required.map { sameKey($0, old) ? candidate.name : $0 }
            }
            if let wantsRequired = candidate.required {
                let present = required.contains { sameKey($0, candidate.name) }
                if wantsRequired && !present { required.append(candidate.name) }
                if !wantsRequired { required.removeAll { sameKey($0, candidate.name) } }
            }
            if !(try equal(originalRequired, required)) {
                root["required"] = .array(required.map(HanlinJSONValue.string))
            }
        } else if candidate.required != nil {
            throw EditError.unsupportedRequired
        }
        result.inputSchema = .object(root)
        return result
    }

    private static func ensureDefaultDestination(_ name: String, replacing original: String?,
                                                 in defaults: [String: HanlinJSONValue]) throws {
        if defaults.keys.contains(where: { key in
            key == name && !(original.map { sameKey(key, $0) } ?? false)
        }) { throw EditError.duplicateName }
    }

    static func removingProperty(_ name: String, from source: Snapshot) throws -> Snapshot {
        guard var members = properties(in: source.inputSchema),
              members.containsKey(name), case .object(var root) = source.inputSchema else {
            throw EditError.changedValue
        }
        var result = source
        members[name] = nil
        root["properties"] = .object(members)
        if let required = requiredNames(in: source.inputSchema) {
            let changed = required.filter { !sameKey($0, name) }
            if changed.count != required.count { root["required"] = .array(changed.map(HanlinJSONValue.string)) }
        } else {
            // Removing a property with an unsupported required shape could
            // silently strand a requirement. Keep it for the advanced editor.
            throw EditError.unsupportedRequired
        }
        if exactValue(name, in: result.defaultInputs) != nil { result.defaultInputs.removeValue(forKey: name) }
        result.inputSchema = .object(root)
        return result
    }

    static func settingType(_ type: PropertyType, in schema: HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .object(var object) = schema else { throw EditError.unsupportedSchema }
        guard type != .unchanged else { return schema }
        object["type"] = type.schemaType.map(HanlinJSONValue.string)
        return .object(object)
    }

    static func settingSchemaDefault(_ value: HanlinJSONValue?, in schema: HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .object(var object) = schema else { throw EditError.unsupportedSchema }
        object["default"] = value
        return .object(object)
    }

    static func exactValue<Value>(_ name: String, in values: [String: Value]) -> Value? {
        guard let key = values.keys.first(where: { sameKey($0, name) }) else { return nil }
        return values[key]
    }

    static func adding<Value>(_ value: Value, named name: String, to source: [String: Value]) throws -> [String: Value] {
        // The original dictionaries use Swift String identity. Do not create
        // two UTF-8 spellings that their storage cannot represent separately.
        guard source[name] == nil else { throw EditError.duplicateName }
        var result = source
        result[name] = value
        return result
    }

    static func renaming<Value>(_ name: String, to replacement: String,
                                in source: [String: Value]) throws -> [String: Value] {
        guard let value = exactValue(name, in: source) else { throw EditError.changedValue }
        guard !sameKey(name, replacement) else { return source }
        guard !source.keys.contains(where: { $0 == replacement && !sameKey($0, name) }) else {
            throw EditError.duplicateName
        }
        var result = source
        result.removeValue(forKey: name)
        result[replacement] = value
        return result
    }

    static func renamingJSONMember(_ name: String, to replacement: String,
                                   in source: HanlinObject<HanlinJSONValue>) throws -> HanlinObject<HanlinJSONValue> {
        guard let value = source[name] else { throw EditError.changedValue }
        guard !sameKey(name, replacement) else { return source }
        guard !source.containsKey(replacement) else { throw EditError.duplicateName }
        var result = source
        result[name] = nil
        result[replacement] = value
        return result
    }

    static func outputReferences(steps: [HanlinWorkflowStep]) -> [HanlinWorkflowExpressionReference] {
        [.init(title: "/inputs", pointer: "/inputs"), .init(title: "/variables", pointer: "/variables")]
            + steps.map { step in
                let component = step.id.replacingOccurrences(of: "~", with: "~0")
                    .replacingOccurrences(of: "/", with: "~1")
                let pointer = "/steps/" + component + "/output"
                return .init(title: pointer, pointer: pointer)
            }
    }
}
