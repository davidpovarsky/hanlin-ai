import Foundation
import HanlinPlatformContracts

/// Edits the original JSON contract without a second schema implementation.
/// HostSchemaValidation and the original profile writer retain authority.
enum HanlinAgentSchemaEditing {
    typealias JSONEditing = HanlinWorkflowInterfaceEditing

    struct Snapshot: Codable {
        let context: [String]
        var schema: HanlinJSONValue?
    }

    struct Property: Codable {
        var name: String
        var schema: HanlinJSONValue
        /// Unknown required-keyword shapes remain untouched.
        var required: Bool?
    }

    enum EditError: Error, Equatable {
        case changedValue, duplicateName, unsupportedProperties, unsupportedRequired
        case requiredSchema, objectRequired, schemaRootRequired
    }

    enum Shape: String, CaseIterable {
        case unchanged = "Keep current shape", object = "Object schema", boolean = "Boolean schema"

        init(_ value: HanlinJSONValue) {
            switch value {
            case .object: self = .object
            case .bool: self = .boolean
            default: self = .unchanged
            }
        }

        var initialValue: HanlinJSONValue {
            switch self {
            case .object, .unchanged: .object([:])
            case .boolean: .bool(true)
            }
        }
    }

    enum Keyword: String, CaseIterable, Identifiable {
        case title, description, defaultValue = "default", allowedValues = "enum"
        case examples, items, additionalProperties
        var id: String { rawValue }
        var title: String {
            switch self {
            case .title: "Schema title"
            case .description: "Schema description"
            case .defaultValue: "Default value"
            case .allowedValues: "Allowed values"
            case .examples: "Examples"
            case .items: "Item schema"
            case .additionalProperties: "Additional properties"
            }
        }
        var isSchema: Bool { self == .items || self == .additionalProperties }
        var initialValue: HanlinJSONValue {
            switch self {
            case .title, .description: .string("")
            case .defaultValue: .null
            case .allowedValues, .examples: .array([])
            case .items: .object([:])
            case .additionalProperties: .bool(true)
            }
        }
    }

    /// The opening context includes the actual profile, field and action
    /// identity. An absent schema is distinct from every supplied JSON value.
    static func committing(_ candidate: Snapshot, expected: Snapshot, current: Snapshot,
                           requiredObject: Bool,
                           validate: (HanlinJSONValue) throws -> Void) throws -> Snapshot {
        guard try JSONEditing.equal(candidate.context, expected.context),
              try JSONEditing.equal(current, expected) else { throw EditError.changedValue }
        if let schema = candidate.schema {
            if requiredObject {
                guard case .object = schema else { throw EditError.objectRequired }
            } else {
                switch schema {
                case .object, .bool: break
                default: throw EditError.schemaRootRequired
                }
            }
            _ = try schema.canonicalJSONData(limits: .unbounded)
            // Only the top-level field supplies the original host compiler.
            // Subschemas must not be compiled separately from their local refs.
            try validate(schema)
        } else if requiredObject {
            throw EditError.requiredSchema
        }
        return candidate
    }

    static func newProperty(named name: String, in schema: HanlinJSONValue) -> Property {
        .init(name: name, schema: .object(["type": .string("string")]),
              required: JSONEditing.requiredNames(in: schema).map { names in
                  names.contains { JSONEditing.sameKey($0, name) }
              })
    }

    static func property(named name: String, in schema: HanlinJSONValue) -> Property? {
        guard let value = JSONEditing.properties(in: schema)?[name] else { return nil }
        return .init(name: name, schema: value,
            required: JSONEditing.requiredNames(in: schema).map { names in
                names.contains { JSONEditing.sameKey($0, name) }
            })
    }

    static func applying(_ candidate: Property, replacing baseline: Property?,
                         in schema: HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .object(var root) = schema,
              var properties = JSONEditing.properties(in: schema) else {
            throw EditError.unsupportedProperties
        }
        if let baseline {
            guard let current = property(named: baseline.name, in: schema),
                  try JSONEditing.equal(current, baseline) else { throw EditError.changedValue }
            if try JSONEditing.equal(candidate, baseline) { return schema }
        }
        let renamed = baseline.map { !JSONEditing.sameKey($0.name, candidate.name) } ?? true
        if renamed, properties.containsKey(candidate.name) { throw EditError.duplicateName }
        if baseline != nil, renamed, JSONEditing.requiredNames(in: schema) == nil {
            throw EditError.unsupportedRequired
        }
        if let baseline { properties[baseline.name] = nil }
        properties[candidate.name] = candidate.schema
        root["properties"] = .object(properties)

        if var required = JSONEditing.requiredNames(in: schema) {
            let previous = required
            if let old = baseline?.name, renamed {
                required = required.map { JSONEditing.sameKey($0, old) ? candidate.name : $0 }
            }
            if let selected = candidate.required {
                let contains = required.contains { JSONEditing.sameKey($0, candidate.name) }
                if selected && !contains { required.append(candidate.name) }
                if !selected { required.removeAll { JSONEditing.sameKey($0, candidate.name) } }
            }
            if try !JSONEditing.equal(required, previous) {
                root["required"] = .array(required.map(HanlinJSONValue.string))
            }
        } else if candidate.required != nil { throw EditError.unsupportedRequired }
        return .object(root)
    }

    static func removingProperty(_ name: String, from schema: HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .object(var root) = schema,
              var properties = JSONEditing.properties(in: schema),
              properties.containsKey(name) else { throw EditError.changedValue }
        guard let required = JSONEditing.requiredNames(in: schema) else { throw EditError.unsupportedRequired }
        properties[name] = nil
        root["properties"] = .object(properties)
        let remaining = required.filter { !JSONEditing.sameKey($0, name) }
        if remaining.count != required.count { root["required"] = .array(remaining.map(HanlinJSONValue.string)) }
        return .object(root)
    }

    static func keyword(_ keyword: Keyword, in schema: HanlinJSONValue) -> HanlinJSONValue? {
        guard case .object(let object) = schema else { return nil }
        return object[keyword.rawValue]
    }

    static func settingKeyword(_ keyword: Keyword, to value: HanlinJSONValue?,
                               expected: HanlinJSONValue?, in schema: HanlinJSONValue) throws -> HanlinJSONValue {
        guard case .object(var object) = schema,
              try JSONEditing.equal(object[keyword.rawValue], expected) else { throw EditError.changedValue }
        object[keyword.rawValue] = value
        _ = try HanlinJSONValue.object(object).canonicalJSONData(limits: .unbounded)
        return .object(object)
    }
}
