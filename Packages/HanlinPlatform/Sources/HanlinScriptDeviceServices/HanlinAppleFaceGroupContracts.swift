import Foundation

public enum HanlinFaceGroupOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, state
    case insertOrUpdateImages = "insert_or_update_images"
    case identifyImages = "identify_images"
    case updateGroups = "update_groups"
    case allFaces = "all_faces", allEntities = "all_entities", allAssets = "all_assets"
    case allFacesByEntity = "all_faces_by_entity", allAssetsByEntity = "all_assets_by_entity"
    case facesByID = "faces_by_id", facesForEntities = "faces_for_entities"
    case facesInAssets = "faces_in_assets", assetsForEntities = "assets_for_entities"
    case deleteAssets = "delete_assets", deleteAllAssets = "delete_all_assets", purge

    public var usesImages: Bool { self == .insertOrUpdateImages || self == .identifyImages }
    public var mutatesGallery: Bool {
        [.insertOrUpdateImages, .updateGroups, .deleteAssets, .deleteAllAssets, .purge].contains(self)
    }
    public var requestKeys: Set<String> {
        let keys: Set<String>
        switch self {
        case .insertOrUpdateImages, .identifyImages: keys = ["sourceIdentifiers", "imagesBase64"]
        case .facesByID: keys = ["faceIDs"]
        case .facesForEntities, .assetsForEntities: keys = ["entityIDs"]
        case .facesInAssets, .deleteAssets: keys = ["assetIDs"]
        default: keys = []
        }
        return keys.union(["operation"])
    }
}

/// Working-directory and external image authority are native Host arguments.
/// This JSON contract deliberately accepts no path, URL or permission token.
public struct HanlinFaceGroupRequest: Codable, Sendable {
    public var operation: HanlinFaceGroupOperation
    public var sourceIdentifiers: [String]?
    public var imagesBase64: [String]?
    public var faceIDs: [String]?
    public var entityIDs: [String]?
    public var assetIDs: [String]?
    public init(operation: HanlinFaceGroupOperation) { self.operation = operation }

    public static func decode(_ json: String, externalImageCount: Int? = nil) throws -> Self {
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String, let operation = HanlinFaceGroupOperation(rawValue: raw) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate(externalImageCount: externalImageCount)
        return result
    }
    public func validate(externalImageCount: Int? = nil) throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        try Self.validateObject(object, keys: operation.requestKeys)
        if operation.usesImages {
            guard let identifiers = sourceIdentifiers else { throw Self.invalid("source_identifiers_required") }
            try Self.identifiers(identifiers)
            guard (imagesBase64 != nil) != (externalImageCount != nil) else { throw Self.invalid("exactly_one_authorized_image_set_required") }
            let count = imagesBase64?.count ?? externalImageCount ?? 0
            guard count > 0, count == identifiers.count else { throw Self.invalid("source_identifiers_must_match_images") }
            if let imagesBase64 { for image in imagesBase64 { _ = try Self.bytes(image) } }
        } else if externalImageCount != nil { throw Self.invalid("images_not_used_by_operation") }
        switch operation {
        case .facesByID:
            guard let faceIDs else { throw Self.invalid("face_ids_required") }; try Self.identifiers(faceIDs)
        case .facesForEntities, .assetsForEntities:
            guard let entityIDs else { throw Self.invalid("entity_ids_required") }; try Self.identifiers(entityIDs)
        case .facesInAssets, .deleteAssets:
            guard let assetIDs else { throw Self.invalid("asset_ids_required") }; try Self.identifiers(assetIDs)
        default: break
        }
    }
    static func bytes(_ encoded: String) throws -> Data {
        guard let data = Data(base64Encoded: encoded), !data.isEmpty else { throw invalid("nonempty_image_base64_required") }
        return data
    }
    static func invalid(_ message: String) -> HanlinAppleDeviceServiceError { .invalidRequest("face_group_" + message) }
    private static func identifiers(_ values: [String]) throws {
        guard !values.isEmpty, Set(values).count == values.count,
              values.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw invalid("nonempty_unique_identifiers_required")
        }
    }
    private static func validateObject(_ value: [String: Any], keys: Set<String>) throws {
        guard Set(value.keys).isSubset(of: keys), !value.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unknown_irrelevant_or_null_parameter")
        }
    }
}

public struct HanlinFaceGroupCapabilities: Codable, Sendable {
    public var apiAvailable: Bool
    public var minimumOSVersion: String
    public var modelReadiness: String
    public var workingDirectoryRequirement: String
    public var nativeSessionPolicy: String
    public var newNativeSessionAvailable: Bool
    public var unavailableReason: String?
}
public struct HanlinFaceGroupNativeBounds: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    /// Raw native CGRect coordinates. No unverified normalization, origin,
    /// orientation transform or link to a different Vision coordinate API.
    public var coordinateSpace: String
}
public struct HanlinFaceGroupFace: Codable, Sendable, Equatable {
    public var faceID: String
    public var assetID: String
    public var entityID: String?
    public var bounds: HanlinFaceGroupNativeBounds
}
public struct HanlinFaceGroupImageFaces: Codable, Sendable, Equatable {
    public var assetID: String
    public var faces: [HanlinFaceGroupFace]
}
public struct HanlinFaceGroupEntityFaces: Codable, Sendable, Equatable {
    public var entityID: String
    public var faces: [HanlinFaceGroupFace]
}
public struct HanlinFaceGroupEntityAssets: Codable, Sendable, Equatable {
    public var entityID: String
    public var assetIDs: [String]
}
public struct HanlinFaceGroupResult: Codable, Sendable {
    public var operation: HanlinFaceGroupOperation
    public var capabilities: HanlinFaceGroupCapabilities?
    public var state: String?
    /// Only completion of the native mutation certifies its acknowledgment.
    /// Provisional ingest observations do not independently certify persistence.
    public var acknowledged = false
    public var imageObservations: [HanlinFaceGroupImageFaces]?
    public var faces: [HanlinFaceGroupFace]?
    public var entityIDs: [String]?
    public var assetIDs: [String]?
    public var facesByEntity: [HanlinFaceGroupEntityFaces]?
    public var assetsByEntity: [HanlinFaceGroupEntityAssets]?
    public var warnings: [String] = []
    public init(operation: HanlinFaceGroupOperation) { self.operation = operation }
}
public enum HanlinAppleFaceGroupError: Error, LocalizedError, Sendable, Equatable {
    case frameworkUnavailable, workingDirectoryRequired, invalidWorkingDirectory, workingDirectoryChanged
    case workingDirectoryBusy, sessionRetired, nativeSessionNotInitialized, nativeProcessAlreadyAdmitted, undecodableImage
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "The public FaceGroupAnalyzer API requires iOS or macOS 27 or later."
        case .workingDirectoryRequired: "The original host must supply its retained native face session and dedicated directory grant."
        case .invalidWorkingDirectory: "The native directory must be an existing writable direct child of the original host's owned root, without a symbolic link or alias to that root."
        case .workingDirectoryChanged: "The admitted native directory or its owned root has changed filesystem identity."
        case .workingDirectoryBusy: "Another original native face operation already owns this session."
        case .sessionRetired: "This native face session has been closed or retired by an irreversible purge dispatch."
        case .nativeSessionNotInitialized: "Native purge requires this session to have opened its own admitted analyzer first."
        case .nativeProcessAlreadyAdmitted: "This application process has already admitted an original native face analyzer. Reuse its active host-owned session. Opening another session after close, purge or a failed attempt requires a new application process."
        case .undecodableImage: "ImageIO could not decode an authorized image. The image was not supplied to native face analysis."
        }
    }
}
