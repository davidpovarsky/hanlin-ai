import Foundation

enum RuntimeJSONValue: Codable, Hashable, Sendable {
    case null
    case boolean(Bool)
    case number(Double)
    case string(String)
    case array([RuntimeJSONValue])
    case object([String: RuntimeJSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .boolean(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([RuntimeJSONValue].self) { self = .array(value) }
        else if let value = try? container.decode([String: RuntimeJSONValue].self) { self = .object(value) }
        else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value") }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .boolean(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

public struct HanlinMiniAppAuthoringDiagnostic: Codable, Hashable, Identifiable, Sendable {
    public let code: String
    public let category: String
    public let message: String
    public let file: String?
    public let line: Int?
    public let column: Int?
    public let endLine: Int?
    public let endColumn: Int?
    public let remediation: String?

    public var id: String {
        [code, category, file ?? "", String(line ?? 0), String(column ?? 0), message].joined(separator: ":")
    }

    public init(code: String, category: String, message: String, file: String? = nil,
                line: Int? = nil, column: Int? = nil, endLine: Int? = nil,
                endColumn: Int? = nil, remediation: String? = nil) {
        self.code = code
        self.category = category
        self.message = message
        self.file = file
        self.line = line
        self.column = column
        self.endLine = endLine
        self.endColumn = endColumn
        self.remediation = remediation
    }
}
