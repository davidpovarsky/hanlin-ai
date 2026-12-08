import Foundation
import HanlinPlatformContracts

/// OpenUI remains an original presentation engine. This declaration lives beside
/// widget presentations in the same installed entrypoint namespace.
public struct HanlinOpenUIPresentationMetadata: Codable, Hashable, Sendable {
    public let contentType: String
    public let sourcePath: String
    public let profileID: String
    public let profileVersion: Int
    public let resultStateKey: String

    public init(sourcePath: String, profileID: String, profileVersion: Int,
                resultStateKey: String) {
        contentType = "openUI"
        self.sourcePath = sourcePath
        self.profileID = profileID
        self.profileVersion = profileVersion
        self.resultStateKey = resultStateKey
    }

    public func validate() throws {
        guard contentType == "openUI", !sourcePath.isEmpty,
              !profileID.isEmpty, profileID.utf8.count <= 256, profileVersion > 0,
              !resultStateKey.isEmpty,
              resultStateKey.utf8.count <= 256,
              !profileID.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              !resultStateKey.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw HanlinOpenUIPresentationMetadataError.invalidDeclaration
        }
        _ = try HanlinJSONValue.string(sourcePath).canonicalJSONData(limits: .canonical)
    }

    /// The source is interpreted by the original OpenUI renderer, never by a
    /// replacement parser or a widget compiler. Compilation verifies its envelope.
    public static func validatedProgram(_ data: Data) throws -> String {
        guard let program = String(data: data, encoding: .utf8),
              !program.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinOpenUIPresentationMetadataError.invalidProgram
        }
        _ = try HanlinJSONValue.string(program).canonicalJSONData(limits: .canonical)
        return program
    }

    private enum CodingKeys: String, CodingKey {
        case contentType, sourcePath, profileID, profileVersion, resultStateKey
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        contentType = try values.decode(String.self, forKey: .contentType)
        sourcePath = try values.decode(String.self, forKey: .sourcePath)
        profileID = try values.decode(String.self, forKey: .profileID)
        profileVersion = try values.decode(Int.self, forKey: .profileVersion)
        resultStateKey = try values.decode(String.self, forKey: .resultStateKey)
        try validate()
    }
}

public enum HanlinOpenUIPresentationMetadataError: Error, Equatable, Sendable {
    case invalidDeclaration, invalidProgram
}

/// Legacy widget JSON is byte-compatible and requires no new discriminator.
public enum HanlinNativePresentationDeclaration: Codable, Hashable, Sendable {
    case widget(HanlinNativePresentationMetadata)
    case openUI(HanlinOpenUIPresentationMetadata)

    private enum CodingKeys: String, CodingKey { case contentType }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let contentType = values.contains(.contentType)
            ? try values.decode(String.self, forKey: .contentType) : nil
        switch contentType {
        case nil, "widget":
            self = .widget(try HanlinNativePresentationMetadata(from: decoder))
        case "openUI":
            self = .openUI(try HanlinOpenUIPresentationMetadata(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(forKey: .contentType, in: values,
                debugDescription: "Unsupported native presentation content type.")
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .widget(let metadata): try metadata.encode(to: encoder)
        case .openUI(let metadata): try metadata.encode(to: encoder)
        }
    }

    public var sourcePath: String {
        switch self {
        case .widget(let metadata): metadata.sourcePath
        case .openUI(let metadata): metadata.sourcePath
        }
    }

    public static func declarations(in manifest: HanlinScriptingManifest) throws -> [String: Self] {
        guard let field = manifest.unknownFields["nativePresentations"] else { return [:] }
        return try JSONDecoder().decode([String: Self].self,
            from: field.canonicalJSONData(limits: .unbounded))
    }
}
