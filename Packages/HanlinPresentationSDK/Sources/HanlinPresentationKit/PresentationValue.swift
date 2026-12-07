import Foundation
import HanlinPlatformContracts

/// JSON transported by the original OpenUI runtime. This is display/form state,
/// never a permission grant, an executable script, or a substitute for Host context.
public enum PresentationValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([PresentationValue])
    case object([String: PresentationValue])

    /// Converts JSON through the original Platform contracts before it enters
    /// the binary64 OpenUI runtime. No Host operation or permission is granted.
    /// Distinct UTF-8 keys which Swift Dictionary would merge are rejected.
    public init(platformJSONValue value: HanlinJSONValue,
                limits: HanlinValueLimits = .canonical) throws {
        // Validate the existing plain-JSON limits before recursive conversion.
        let data = try value.canonicalJSONData(limits: limits)
        _ = try HanlinValue(jsonValue: value).jsonValue(destination: .javaScriptBinary64)
        try Self.validatePlatformObjectKeys(value, path: "")
        self = try JSONDecoder().decode(Self.self, from: data)
    }

    private static func validatePlatformObjectKeys(_ value: HanlinJSONValue, path: String) throws {
        switch value {
        case .object(let members):
            var keys = Set<String>()
            for (key, child) in members {
                let childPath = path + "/" + key
                    .replacingOccurrences(of: "~", with: "~0")
                    .replacingOccurrences(of: "/", with: "~1")
                guard keys.insert(key).inserted else {
                    throw PresentationValueConversionError.objectKeyCollision(path: childPath)
                }
                try validatePlatformObjectKeys(child, path: childPath)
            }
        case .array(let values):
            for (index, child) in values.enumerated() {
                try validatePlatformObjectKeys(child, path: path + "/" + String(index))
            }
        case .null, .bool, .integer, .number, .string:
            break
        }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let value = try? c.decode(Bool.self) { self = .bool(value) }
        else if let value = try? c.decode(Double.self) { self = .number(value) }
        else if let value = try? c.decode(String.self) { self = .string(value) }
        else if let value = try? c.decode([PresentationValue].self) { self = .array(value) }
        else { self = .object(try c.decode([String: PresentationValue].self)) }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }

    public var string: String? { if case .string(let value) = self { value } else { nil } }
    public var number: Double? { if case .number(let value) = self { value } else { nil } }
    public var bool: Bool? { if case .bool(let value) = self { value } else { nil } }
    public var array: [PresentationValue]? { if case .array(let value) = self { value } else { nil } }
    public var object: [String: PresentationValue]? { if case .object(let value) = self { value } else { nil } }

    public var displayText: String {
        switch self {
        case .string(let value): value
        case .number(let value): value.formatted(.number.precision(.fractionLength(0...4)))
        case .bool(let value): value ? "true" : "false"
        case .null: ""
        case .array, .object: (try? String(decoding: JSONEncoder().encode(self), as: UTF8.self)) ?? ""
        }
    }
}

/// A valid Platform object can contain Unicode-equivalent, byte-distinct keys.
/// The original OpenUI state uses Swift Dictionary and cannot preserve both.
public enum PresentationValueConversionError: Error, Equatable, Sendable {
    case objectKeyCollision(path: String)
}
