import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Generates transport types from the same request/response schemas used by
    /// discovery. Unknown is reserved for data whose native schema is open.
    public static func typeScriptDeclarations() throws -> String {
        var lines = [
            "// Generated from HanlinAppleCapabilityCatalog; do not hand-edit.",
            "export interface HanlinAppleOperationMap {"
        ]
        for entry in operations {
            let request = try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8)) as? [String: Any] ?? [:]
            let response = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8)) as? [String: Any] ?? [:]
            lines.append("  \(quoted(entry.operationID)): { parameters: \(typeScriptType(request)); result: \(typeScriptType(response)) };")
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

    private static func quoted(_ text: String) -> String {
        do {
            let data = try JSONSerialization.data(withJSONObject: text, options: [.fragmentsAllowed])
            return String(decoding: data, as: UTF8.self)
        } catch { preconditionFailure("Invalid string in Apple schema") }
    }

    private static func typeScriptType(_ schema: [String: Any]) -> String {
        if let constant = schema["const"] as? String { return quoted(constant) }
        if let values = schema["enum"] as? [String] { return values.map(quoted).joined(separator: " | ") }
        if let choices = schema["anyOf"] as? [[String: Any]] {
            return choices.map(typeScriptType).joined(separator: " | ")
        }
        if let types = schema["type"] as? [String] {
            return types.map { typeScriptType(["type": $0]) }.joined(separator: " | ")
        }
        switch schema["type"] as? String {
        case "string": return "string"
        case "number", "integer": return "number"
        case "boolean": return "boolean"
        case "null": return "null"
        case "array":
            return "Array<\(typeScriptType(schema["items"] as? [String: Any] ?? [:]))>"
        case "object":
            guard let properties = schema["properties"] as? [String: Any] else {
                return "Record<string, unknown>"
            }
            let required = Set(schema["required"] as? [String] ?? [])
            let fields = properties.keys.sorted().map { key in
                let optional = required.contains(key) ? "" : "?"
                return "\(quoted(key))\(optional): \(typeScriptType(properties[key] as? [String: Any] ?? [:]));"
            }
            return "{ " + fields.joined(separator: " ") + " }"
        default: return "unknown"
        }
    }
}
