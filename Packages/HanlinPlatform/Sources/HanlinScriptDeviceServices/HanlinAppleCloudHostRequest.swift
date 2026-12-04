import Foundation
import HanlinPlatformContracts

/// The original Host and every adapter use this one strict argument projection.
/// It never constructs a container, schema, resource grant or execution context.
public enum HanlinAppleCloudHostRequest: Sendable {
    case core(HanlinAppleCloudRequest)
    case changes(HanlinAppleCloudChangesRequest)
    case exportAsset(HanlinAppleCloudAssetRequest)
    case prepareShare(HanlinAppleCloudShareRequest)
    case ensureZone(HanlinAppleCloudCollectionRequest)
    case ensureSubscription(HanlinAppleCloudCollectionRequest)
    case removeSubscription(HanlinAppleCloudCollectionRequest)

    public static func decode(operationID: String, parametersJSON: String) throws -> Self {
        guard operationID.hasPrefix("cloudkit.") else {
            throw HanlinAppleCloudError.invalidRequest("cloud_host_operation_or_parameters")
        }
        try HanlinAppleCloudRequest.validateWireByteCount(parametersJSON.utf8.count)
        guard case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_host_operation_or_parameters")
        }
        let action = String(operationID.dropFirst("cloudkit.".count))
        if let operation = parameters["operation"], operation != .string(action) {
            throw HanlinAppleCloudError.invalidRequest("cloud_operation_id_mismatch")
        }
        if let operation = HanlinAppleCloudOperation(rawValue: action) {
            parameters["operation"] = .string(operation.rawValue)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinAppleCloudRequest.decode(json)
            for mutation in request.mutations {
                for handle in mutation.assets.values { try HanlinAppleCloudValidation.identifier(handle) }
            }
            return .core(request)
        }
        parameters["operation"] = nil
        let data = try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded)
        let decoder = JSONDecoder()
        switch action {
        case "changes": return .changes(try decoder.decode(HanlinAppleCloudChangesRequest.self, from: data))
        case "export_asset": return .exportAsset(try decoder.decode(HanlinAppleCloudAssetRequest.self, from: data))
        case "prepare_share": return .prepareShare(try decoder.decode(HanlinAppleCloudShareRequest.self, from: data))
        case "ensure_zone": return .ensureZone(try decoder.decode(HanlinAppleCloudCollectionRequest.self, from: data))
        case "ensure_subscription": return .ensureSubscription(try decoder.decode(HanlinAppleCloudCollectionRequest.self, from: data))
        case "remove_subscription": return .removeSubscription(try decoder.decode(HanlinAppleCloudCollectionRequest.self, from: data))
        default: throw HanlinAppleCloudError.operationNotApproved
        }
    }

    /// The original Host's array of already-authorized resources must follow
    /// this deterministic order. A handle identifies a resource; it grants none.
    public var orderedAssetHandles: [String] {
        guard case .core(let request) = self, request.operation == .modify else { return [] }
        return Set(request.mutations.flatMap { $0.assets.values }).sorted()
    }

    public var hasWriteEffect: Bool {
        switch self {
        case .core(let request): return request.operation == .modify
        case .changes: return false
        case .exportAsset, .prepareShare, .ensureZone, .ensureSubscription, .removeSubscription: return true
        }
    }

    /// Resolving adapters must use the returned canonical order. Missing,
    /// duplicate and extra handles fail before reading any attachment.
    public func validateAttachmentHandles(_ supplied: [String]?) throws -> [String] {
        let expected = orderedAssetHandles
        guard let supplied else {
            guard expected.isEmpty else { throw HanlinAppleCloudError.invalidRequest("cloud_asset_attachments_required") }
            return []
        }
        guard !supplied.isEmpty, supplied.count == Set(supplied).count,
              Set(supplied) == Set(expected) else {
            throw HanlinAppleCloudError.invalidRequest("cloud_asset_attachment_set_mismatch")
        }
        return expected
    }

    public func bindAlreadyAuthorizedAssets(_ inputs: [HanlinAppleResourceInput]) throws -> [String: HanlinAppleResourceInput] {
        let handles = orderedAssetHandles
        guard handles.count == inputs.count else {
            throw HanlinAppleCloudError.invalidRequest("cloud_asset_resource_count_mismatch")
        }
        return Dictionary(uniqueKeysWithValues: zip(handles, inputs))
    }
}

public struct HanlinAppleCloudCollectionRequest: Codable, Sendable {
    public let collectionID: String
    private enum CodingKeys: String, CodingKey { case collectionID }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["collectionID"])
        collectionID = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .collectionID)
        try HanlinAppleCloudValidation.identifier(collectionID)
    }
}

public struct HanlinAppleCloudShareRequest: Codable, Sendable {
    public let collectionID: String
    public let recordName: String
    private enum CodingKeys: String, CodingKey { case collectionID, recordName }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["collectionID", "recordName"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        collectionID = try c.decode(String.self, forKey: .collectionID)
        recordName = try c.decode(String.self, forKey: .recordName)
        try HanlinAppleCloudValidation.identifier(collectionID)
        try HanlinAppleCloudValidation.recordName(recordName)
    }
}

public struct HanlinAppleCloudAssetRequest: Codable, Sendable {
    public let collectionID: String
    public let scope: HanlinAppleCloudScope
    public let recordName: String
    public let field: String
    private enum CodingKeys: String, CodingKey { case collectionID, scope, recordName, field }
    public init(from decoder: Decoder) throws {
        try HanlinAppleCloudWire.rejectUnknown(decoder, allowed: ["collectionID", "scope", "recordName", "field"])
        let c = try decoder.container(keyedBy: CodingKeys.self)
        collectionID = try c.decode(String.self, forKey: .collectionID)
        scope = try c.decodeIfPresent(HanlinAppleCloudScope.self, forKey: .scope) ?? .privateDatabase
        recordName = try c.decode(String.self, forKey: .recordName)
        field = try c.decode(String.self, forKey: .field)
        try HanlinAppleCloudValidation.identifier(collectionID)
        try HanlinAppleCloudValidation.recordName(recordName)
        try HanlinAppleCloudValidation.schemaName(field)
    }
}
