import Foundation

public enum HanlinScriptingSystemResult: Sendable {
    case null
    case bool(Bool)
    case integer(Int)
    case string(String?)
    case strings([String]?)
    case pasteboardItems([HanlinScriptingPasteboardItem]?)

    var nativeObject: Any {
        switch self {
        case .null: NSNull()
        case let .bool(value): value
        case let .integer(value): value
        case let .string(value): value ?? NSNull()
        case let .strings(value): value ?? NSNull()
        case let .pasteboardItems(value): value?.map(\.nativeObject) ?? NSNull()
        }
    }
}

public struct HanlinScriptingPasteboardItem: Sendable {
    public enum Representation: Sendable {
        case string(String)
        case data(Data)
        case image(Data)

        fileprivate var nativeObject: [String: String] {
            switch self {
            case let .string(value): ["kind": "string", "value": value]
            case let .data(value): ["kind": "data", "value": value.base64EncodedString()]
            case let .image(value): ["kind": "image", "value": value.base64EncodedString()]
            }
        }
    }

    public let representations: [String: Representation]

    public init(representations: [String: Representation]) {
        self.representations = representations
    }

    fileprivate var nativeObject: [String: [String: String]] {
        representations.mapValues(\.nativeObject)
    }
}

public typealias HanlinScriptingSystemLoader = @MainActor @Sendable (
    _ operation: String,
    _ payloadJSON: String
) async throws -> HanlinScriptingSystemResult

public enum HanlinScriptingUnavailableSystemLoader {
    public static func load(operation: String, payloadJSON: String) async throws -> HanlinScriptingSystemResult {
        _ = operation
        _ = payloadJSON
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "service_unavailable",
            message: "The requested system service is unavailable."
        )
    }
}

public struct HanlinScriptingNativeError: Error, Sendable {
    public let name: String
    public let code: String
    public let message: String

    public init(name: String, code: String, message: String) {
        self.name = name
        self.code = code
        self.message = message
    }
}

enum HanlinScriptingNativeJSON {
    static func decodeObject(_ json: String, maximumBytes: Int? = nil) throws -> [String: Any] {
        guard maximumBytes.map({ json.utf8.count <= $0 }) ?? true,
              let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HanlinScriptingNativeError(
                name: "TypeError",
                code: "invalid_payload",
                message: "The native request payload is invalid."
            )
        }
        return object
    }

    static func success(_ value: Any) -> String {
        encode(["ok": true, "value": value])
    }

    static func failure(_ error: Error) -> String {
        let native = error as? HanlinScriptingNativeError ?? .init(
            name: "Error",
            code: "native_failure",
            message: "The native operation failed."
        )
        return encode([
            "ok": false,
            "error": ["name": native.name, "code": native.code, "message": native.message],
        ])
    }

    private static func encode(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8) else {
            return #"{"ok":false,"error":{"name":"Error","code":"encoding_failure","message":"The native result could not be encoded."}}"#
        }
        return string
    }
}
