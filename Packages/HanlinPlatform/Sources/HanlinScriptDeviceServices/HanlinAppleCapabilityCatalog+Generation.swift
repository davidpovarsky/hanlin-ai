import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Generates transport types from the same request/response schemas used by
    /// discovery. Local JSON Schema definitions become reusable named types.
    public static func typeScriptDeclarations() throws -> String {
        let entries = try operations.map { entry in
            let request = try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8)) as? [String: Any] ?? [:]
            let response = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8)) as? [String: Any] ?? [:]
            return (entry: entry, request: request, response: response)
        }
        var definitions: [String: [String: Any]] = [:]
        for entry in entries {
            for schema in [entry.request, entry.response] {
                for (name, value) in schema["$defs"] as? [String: [String: Any]] ?? [:] {
                    guard name.range(of: "^[A-Za-z_$][A-Za-z0-9_$]*$", options: .regularExpression) != nil else {
                        throw HanlinAppleSchemaGenerationError.invalidDefinitionName(name)
                    }
                    if let existing = definitions[name], jsonSchema(existing) != jsonSchema(value) {
                        throw HanlinAppleSchemaGenerationError.conflictingDefinition(name)
                    }
                    definitions[name] = value
                }
            }
        }
        let names = Set(definitions.keys)
        var lines = ["// Generated from HanlinAppleCapabilityCatalog; do not hand-edit."]
        for name in definitions.keys.sorted() {
            lines.append("export type \(name) = \(try typeScriptType(definitions[name] ?? [:], definitions: names));")
        }
        lines.append("export interface HanlinAppleOperationMap {")
        for entry in entries {
            lines.append("  \(quoted(entry.entry.operationID)): { parameters: \(try typeScriptType(entry.request, definitions: names)); result: \(try typeScriptType(entry.response, definitions: names)) };")
        }
        lines += [
            "}",
            "export type HanlinAppleOperationID = keyof HanlinAppleOperationMap;",
            "export type HanlinAppleParameters<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['parameters'];",
            "export type HanlinAppleResult<K extends HanlinAppleOperationID> = HanlinAppleOperationMap[K]['result'];",
            "export interface HanlinAppleCapabilityQuery { text?: string; family?: string; framework?: string; consumer?: string; implementedOnly?: boolean; }",
            ""
        ]
        return lines.joined(separator: "\n")
    }

    /// Retains every schema reachable from the actual response shape without
    /// repeating unrelated family DTOs in each capability discovery result.
    static func reachableDefinitions(in schema: [String: Any], definitions: [String: Any]) -> [String: Any] {
        func references(_ value: Any) -> Set<String> {
            if let object = value as? [String: Any] {
                var result: Set<String> = []
                if let reference = object["$ref"] as? String, reference.hasPrefix("#/$defs/") {
                    result.insert(String(reference.dropFirst("#/$defs/".count)))
                }
                for child in object.values { result.formUnion(references(child)) }
                return result
            }
            if let array = value as? [Any] {
                return array.reduce(into: Set<String>()) { $0.formUnion(references($1)) }
            }
            return []
        }
        var pending = references(schema)
        var result: [String: Any] = [:]
        while let name = pending.popFirst() {
            guard result[name] == nil, let value = definitions[name] else { continue }
            result[name] = value
            pending.formUnion(references(value).filter { result[$0] == nil })
        }
        return result
    }

    private static func quoted(_ text: String) -> String {
        do {
            let data = try JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed])
            return String(decoding: data, as: UTF8.self)
        } catch { preconditionFailure("Invalid string in Apple schema") }
    }

    private static func typeScriptType(_ schema: [String: Any], definitions: Set<String>) throws -> String {
        if let reference = schema["$ref"] as? String {
            let prefix = "#/$defs/"
            guard reference.hasPrefix(prefix) else {
                throw HanlinAppleSchemaGenerationError.unsupportedReference(reference)
            }
            let name = String(reference.dropFirst(prefix.count))
            guard definitions.contains(name) else { throw HanlinAppleSchemaGenerationError.missingDefinition(name) }
            return name
        }
        if let constant = schema["const"] as? String { return quoted(constant) }
        if let values = schema["enum"] as? [String] {
            return values.isEmpty ? "never" : values.map(quoted).joined(separator: " | ")
        }
        if let choices = (schema["anyOf"] ?? schema["oneOf"]) as? [[String: Any]] {
            return try choices.map { try typeScriptType($0, definitions: definitions) }.joined(separator: " | ")
        }
        if let types = schema["type"] as? [String] {
            return try types.map { try typeScriptType(["type": $0], definitions: definitions) }.joined(separator: " | ")
        }
        switch schema["type"] as? String {
        case "string": return "string"
        case "number", "integer": return "number"
        case "boolean": return "boolean"
        case "null": return "null"
        case "array":
            return "Array<\(try typeScriptType(schema["items"] as? [String: Any] ?? [:], definitions: definitions))>"
        case "object":
            guard let properties = schema["properties"] as? [String: Any], !properties.isEmpty else {
                if let additional = schema["additionalProperties"] as? [String: Any] {
                    return "Record<string, \(try typeScriptType(additional, definitions: definitions))>"
                }
                return schema["additionalProperties"] as? Bool == false ? "Record<string, never>" : "Record<string, unknown>"
            }
            let required = Set(schema["required"] as? [String] ?? [])
            var fields = try properties.keys.sorted().map { key in
                let optional = required.contains(key) ? "" : "?"
                return "\(quoted(key))\(optional): \(try typeScriptType(properties[key] as? [String: Any] ?? [:], definitions: definitions));"
            }
            if let additional = schema["additionalProperties"] as? [String: Any] {
                // A TypeScript index signature must also accept named properties.
                var values = Set(try properties.values.map { try typeScriptType($0 as? [String: Any] ?? [:], definitions: definitions) })
                values.insert(try typeScriptType(additional, definitions: definitions))
                if required.count < properties.count { values.insert("undefined") }
                fields.append("[key: string]: " + values.sorted().joined(separator: " | ") + ";")
            } else if schema["additionalProperties"] as? Bool == true {
                fields.append("[key: string]: unknown;")
            }
            return "{ " + fields.joined(separator: " ") + " }"
        default: return "unknown"
        }
    }
}

private enum HanlinAppleSchemaGenerationError: Error {
    case invalidDefinitionName(String)
    case conflictingDefinition(String)
    case unsupportedReference(String)
    case missingDefinition(String)
}
