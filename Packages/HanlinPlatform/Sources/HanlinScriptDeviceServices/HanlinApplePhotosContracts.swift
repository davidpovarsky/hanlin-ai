import Foundation

public enum HanlinPhotosOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status"
    case requestAuthorization = "request_authorization"
    case queryAssets = "query_assets"
    case getAsset = "get_asset"
    case listAlbums = "list_albums"
    case getAlbum = "get_album"
    case listResources = "list_resources"
    case image, imageData = "image_data", readResource = "read_resource"
    case createAsset = "create_asset", updateAssets = "update_assets"
    case revertAssets = "revert_assets", deleteAssets = "delete_assets"
    case createAlbum = "create_album", renameAlbum = "rename_album", deleteAlbums = "delete_albums"
    case addToAlbum = "add_to_album", removeFromAlbum = "remove_from_album", reorderAlbum = "reorder_album"
    case currentChangeToken = "current_change_token", changes

    public var changesData: Bool {
        [.createAsset, .updateAssets, .revertAssets, .deleteAssets, .createAlbum, .renameAlbum,
         .deleteAlbums, .addToAlbum, .removeFromAlbum, .reorderAlbum].contains(self)
    }
    public var requestKeys: Set<String> {
        let fields: [String]
        switch self {
        case .authorizationStatus, .requestAuthorization: fields = ["accessLevel"]
        case .queryAssets: fields = ["query"]
        case .getAsset: fields = ["assetID", "includeExtendedMetadata"]
        case .listAlbums: fields = ["albumIDs", "albumTypes", "albumSubtype", "titleContains", "includeAssetCount", "offset", "limit"]
        case .getAlbum: fields = ["albumID", "includeAssetCount"]
        case .listResources: fields = ["assetID"]
        case .image, .imageData: fields = ["assetID", "imageOptions"]
        case .readResource: fields = ["resource", "networkAccessAllowed"]
        case .createAsset: fields = ["inputsBase64", "resources", "fields", "albumID", "accessLevel"]
        case .updateAssets: fields = ["assetIDs", "fields"]
        case .revertAssets: fields = ["assetIDs", "originalResourceChoice"]
        case .deleteAssets: fields = ["assetIDs"]
        case .createAlbum: fields = ["title", "assetIDs"]
        case .renameAlbum: fields = ["albumID", "title"]
        case .deleteAlbums: fields = ["albumIDs"]
        case .addToAlbum, .removeFromAlbum, .reorderAlbum: fields = ["albumID", "assetIDs"]
        case .currentChangeToken: fields = []
        case .changes: fields = ["changeTokenBase64", "objectTypes"]
        }
        return Set(fields + ["operation"])
    }
}

public enum HanlinPhotosAccessLevel: String, Codable, CaseIterable, Sendable { case readWrite, addOnly }
public enum HanlinPhotosMediaType: String, Codable, CaseIterable, Sendable { case image, video, audio, unknown }
public enum HanlinPhotosSourceType: String, Codable, CaseIterable, Sendable { case userLibrary, cloudShared, iTunesSynced }
public enum HanlinPhotosAlbumType: String, Codable, CaseIterable, Sendable { case album, smartAlbum }
public enum HanlinPhotosSortKey: String, Codable, CaseIterable, Sendable {
    case creationDate, modificationDate, addedDate, duration, pixelWidth, pixelHeight, identifier
}
public struct HanlinPhotosSort: Codable, Sendable {
    public var key: HanlinPhotosSortKey
    public var ascending: Bool
    public init(key: HanlinPhotosSortKey, ascending: Bool = false) { self.key = key; self.ascending = ascending }
}
public struct HanlinPhotosQuery: Codable, Sendable {
    /// Nil/nil uses the OS-granted library. Supplying an empty selection matches
    /// no assets; it never broadens an application-owned empty grant.
    public var assetIDs: [String]?
    public var albumIDs: [String]?
    public var mediaTypes: [HanlinPhotosMediaType]?
    public var subtypeMask: UInt?
    public var sourceTypes: [HanlinPhotosSourceType]?
    public var favorite: Bool?
    public var hidden: Bool?
    public var includeHidden: Bool?
    public var includeAllBurstAssets: Bool?
    public var burstIdentifier: String?
    public var creationStart: String?
    public var creationEnd: String?
    public var modificationStart: String?
    public var modificationEnd: String?
    public var minimumDuration: Double?
    public var maximumDuration: Double?
    public var minimumPixelWidth: Int?
    public var minimumPixelHeight: Int?
    public var maximumPixelWidth: Int?
    public var maximumPixelHeight: Int?
    public var sort: [HanlinPhotosSort]?
    public var offset: Int?
    public var limit: Int?
    public var includeExtendedMetadata: Bool?
    public init() {}
    public static let keys: Set<String> = [
        "assetIDs", "albumIDs", "mediaTypes", "subtypeMask", "sourceTypes", "favorite", "hidden",
        "includeHidden", "includeAllBurstAssets", "burstIdentifier", "creationStart", "creationEnd",
        "modificationStart", "modificationEnd", "minimumDuration", "maximumDuration",
        "minimumPixelWidth", "minimumPixelHeight", "maximumPixelWidth", "maximumPixelHeight",
        "sort", "offset", "limit", "includeExtendedMetadata"
    ]
    public func validate() throws {
        try HanlinPhotosValidation.identifiers(assetIDs); try HanlinPhotosValidation.identifiers(albumIDs)
        if let burstIdentifier { try HanlinPhotosValidation.identifier(burstIdentifier) }
        try HanlinPhotosValidation.pagination(offset: offset, limit: limit)
        if let mediaTypes, Set(mediaTypes).count != mediaTypes.count { throw HanlinPhotosValidation.invalid("duplicate_media_types") }
        if let sourceTypes, Set(sourceTypes).count != sourceTypes.count { throw HanlinPhotosValidation.invalid("duplicate_source_types") }
        if let sort, Set(sort.map(\.key)).count != sort.count { throw HanlinPhotosValidation.invalid("duplicate_sort_keys") }
        try HanlinPhotosValidation.dateRange(creationStart, creationEnd)
        try HanlinPhotosValidation.dateRange(modificationStart, modificationEnd)
        for value in [minimumDuration, maximumDuration].compactMap({ $0 }) {
            guard value.isFinite, value >= 0 else { throw HanlinPhotosValidation.invalid("invalid_duration_filter") }
        }
        if let a = minimumDuration, let b = maximumDuration, a > b { throw HanlinPhotosValidation.invalid("reversed_duration_filter") }
        for pair in [(minimumPixelWidth, maximumPixelWidth), (minimumPixelHeight, maximumPixelHeight)] {
            for value in [pair.0, pair.1].compactMap({ $0 }) where value < 0 { throw HanlinPhotosValidation.invalid("invalid_pixel_filter") }
            if let a = pair.0, let b = pair.1, a > b { throw HanlinPhotosValidation.invalid("reversed_pixel_filter") }
        }
        if hidden == true && includeHidden == false { throw HanlinPhotosValidation.invalid("hidden_filter_conflicts_with_exclusion") }
    }
}

public struct HanlinPhotosLocation: Codable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var altitude: Double?
    public var horizontalAccuracy: Double?
    public var verticalAccuracy: Double?
    public var timestamp: String?
    public init(latitude: Double, longitude: Double, altitude: Double? = nil,
                horizontalAccuracy: Double? = nil, verticalAccuracy: Double? = nil, timestamp: String? = nil) {
        self.latitude = latitude; self.longitude = longitude; self.altitude = altitude
        self.horizontalAccuracy = horizontalAccuracy; self.verticalAccuracy = verticalAccuracy; self.timestamp = timestamp
    }
    public func validate() throws {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude),
              [altitude, horizontalAccuracy, verticalAccuracy].compactMap({ $0 }).allSatisfy(\.isFinite) else {
            throw HanlinPhotosValidation.invalid("invalid_location")
        }
        if let timestamp { _ = try HanlinPhotosValidation.date(timestamp) }
    }
}
public struct HanlinPhotosAssetFields: Codable, Sendable {
    public var creationDate: String?
    public var location: HanlinPhotosLocation?
    public var favorite: Bool?
    public var hidden: Bool?
    public var rating: Int?
    public var caption: String?
    public var keywordsToAdd: [String]?
    public var keywordsToRemove: [String]?
    public var livePhotoVideoPlaybackEnabled: Bool?
    public var originalResourceChoice: String?
    public var clearFields: [String]?
    public init() {}
    public static let keys: Set<String> = ["creationDate", "location", "favorite", "hidden", "rating", "caption",
        "keywordsToAdd", "keywordsToRemove", "livePhotoVideoPlaybackEnabled", "originalResourceChoice", "clearFields"]
    public func validate() throws {
        if let creationDate { _ = try HanlinPhotosValidation.date(creationDate) }
        try location?.validate()
        if let rating, !(0...5).contains(rating) { throw HanlinPhotosValidation.invalid("rating_requires_native_zero_to_five") }
        if let originalResourceChoice, !["compressed", "raw"].contains(originalResourceChoice) {
            throw HanlinPhotosValidation.invalid("invalid_original_resource_choice")
        }
        for values in [keywordsToAdd, keywordsToRemove].compactMap({ $0 }) {
            guard !values.isEmpty, values.allSatisfy({ !$0.isEmpty }), Set(values).count == values.count else {
                throw HanlinPhotosValidation.invalid("invalid_keywords")
            }
        }
        if !Set(keywordsToAdd ?? []).intersection(Set(keywordsToRemove ?? [])).isEmpty {
            throw HanlinPhotosValidation.invalid("keyword_add_remove_conflict")
        }
        if let clearFields {
            guard Set(clearFields).count == clearFields.count,
                  Set(clearFields).isSubset(of: ["creationDate", "location", "caption"]),
                  !(clearFields.contains("creationDate") && creationDate != nil),
                  !(clearFields.contains("location") && location != nil),
                  !(clearFields.contains("caption") && caption != nil) else {
                throw HanlinPhotosValidation.invalid("invalid_or_conflicting_clear_fields")
            }
        }
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as! [String: Any]
        guard object.keys.contains(where: { $0 != "clearFields" }) || !(clearFields ?? []).isEmpty else {
            throw HanlinPhotosValidation.invalid("empty_asset_patch")
        }
    }
}
public enum HanlinPhotosImageVersion: String, Codable, CaseIterable, Sendable { case current, unadjusted, original }
public enum HanlinPhotosImageFormat: String, Codable, CaseIterable, Sendable { case jpeg, png }
public enum HanlinPhotosImageContentMode: String, Codable, CaseIterable, Sendable { case aspectFit, aspectFill }
public struct HanlinPhotosCrop: Codable, Sendable {
    public var x: Double, y: Double, width: Double, height: Double
    public init(x: Double, y: Double, width: Double, height: Double) { self.x = x; self.y = y; self.width = width; self.height = height }
}
public struct HanlinPhotosImageOptions: Codable, Sendable {
    public var width: Int?
    public var height: Int?
    public var contentMode: HanlinPhotosImageContentMode?
    public var version: HanlinPhotosImageVersion?
    public var crop: HanlinPhotosCrop?
    public var networkAccessAllowed: Bool?
    public var format: HanlinPhotosImageFormat?
    public var compressionQuality: Double?
    public var preferHDR: Bool?
    public var targetHDRHeadroom: Double?
    public init() {}
    public static let keys: Set<String> = ["width", "height", "contentMode", "version", "crop",
        "networkAccessAllowed", "format", "compressionQuality", "preferHDR", "targetHDRHeadroom"]
    public func validate(imageData: Bool = false) throws {
        guard (width == nil) == (height == nil), width.map({ $0 > 0 }) ?? true, height.map({ $0 > 0 }) ?? true else {
            throw HanlinPhotosValidation.invalid("image_dimensions_must_be_positive_pair")
        }
        if let compressionQuality, !compressionQuality.isFinite || !(0...1).contains(compressionQuality) {
            throw HanlinPhotosValidation.invalid("invalid_jpeg_quality")
        }
        if format == .png && compressionQuality != nil { throw HanlinPhotosValidation.invalid("jpeg_quality_not_applicable_to_png") }
        if let targetHDRHeadroom, !targetHDRHeadroom.isFinite || !(targetHDRHeadroom == 0 || targetHDRHeadroom >= 1) {
            throw HanlinPhotosValidation.invalid("invalid_native_hdr_headroom")
        }
        if let crop {
            guard [crop.x, crop.y, crop.width, crop.height].allSatisfy(\.isFinite),
                  crop.x >= 0, crop.y >= 0, crop.width > 0, crop.height > 0,
                  crop.x + crop.width <= 1, crop.y + crop.height <= 1,
                  width != nil else { throw HanlinPhotosValidation.invalid("crop_requires_normalized_rectangle_and_target_dimensions") }
        }
        if imageData && (width != nil || height != nil || contentMode != nil || crop != nil || format != nil || compressionQuality != nil || targetHDRHeadroom != nil) {
            throw HanlinPhotosValidation.invalid("image_data_returns_native_bytes_without_render_options")
        }
    }
}
public struct HanlinPhotosCreationResource: Codable, Sendable {
    /// Native PHAssetResourceType raw value. Apple's supportsAssetResourceTypes
    /// validates the complete combination (including paired Live Photo assets).
    public var type: Int
    public var filename: String?
    public var contentType: String?
    public init(type: Int, filename: String? = nil, contentType: String? = nil) {
        self.type = type; self.filename = filename; self.contentType = contentType
    }
}
public struct HanlinPhotosResourceReference: Codable, Equatable, Sendable {
    public var assetID: String
    /// One-based position in the native assetResources result.
    public var index: Int
    public var assetRevision: Double
    public var type: Int
    public var contentType: String
    public var filename: String?
    public init(assetID: String, index: Int, assetRevision: Double, type: Int, contentType: String, filename: String? = nil) {
        self.assetID = assetID; self.index = index; self.assetRevision = assetRevision
        self.type = type; self.contentType = contentType; self.filename = filename
    }
}
public struct HanlinPhotosOperationRequest: Codable, Sendable {
    public var operation: HanlinPhotosOperation
    public var accessLevel: HanlinPhotosAccessLevel?
    public var query: HanlinPhotosQuery?
    public var assetID: String?
    public var assetIDs: [String]?
    public var albumID: String?
    public var albumIDs: [String]?
    public var albumTypes: [HanlinPhotosAlbumType]?
    public var albumSubtype: Int?
    public var titleContains: String?
    public var title: String?
    public var includeExtendedMetadata: Bool?
    public var includeAssetCount: Bool?
    public var offset: Int?
    public var limit: Int?
    public var imageOptions: HanlinPhotosImageOptions?
    public var resource: HanlinPhotosResourceReference?
    public var networkAccessAllowed: Bool?
    public var resources: [HanlinPhotosCreationResource]?
    public var inputsBase64: [String]?
    public var fields: HanlinPhotosAssetFields?
    public var originalResourceChoice: String?
    public var changeTokenBase64: String?
    public var objectTypes: [String]?
    public init(operation: HanlinPhotosOperation) { self.operation = operation }

    public static func decode(_ json: String, externalInputCount: Int = 0) throws -> Self {
        try decode(json, externalInputCount: externalInputCount, inputBudget: .standard)
    }

    public static func decode(_ json: String, externalInputCount: Int = 0,
                              inputBudget: HanlinAppleMediaInputBudget) throws -> Self {
        guard externalInputCount >= 0 else { throw HanlinPhotosValidation.invalid("negative_external_input_count") }
        try inputBudget.validateWireByteCount(json.utf8.count, externalInputs: externalInputCount > 0)
        if externalInputCount > 0 { try inputBudget.validateInputCount(externalInputCount) }
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let operation = (object["operation"] as? String).flatMap(HanlinPhotosOperation.init(rawValue:)) else {
            throw HanlinPhotosValidation.invalid("invalid_operation")
        }
        try HanlinPhotosValidation.object(object, keys: operation.requestKeys)
        if let query = object["query"] as? [String: Any] {
            try HanlinPhotosValidation.object(query, keys: HanlinPhotosQuery.keys)
            if let sorts = query["sort"] as? [[String: Any]] {
                for sort in sorts { try HanlinPhotosValidation.object(sort, keys: ["key", "ascending"]) }
            }
        }
        if let fields = object["fields"] as? [String: Any] {
            try HanlinPhotosValidation.object(fields, keys: HanlinPhotosAssetFields.keys)
            if let location = fields["location"] as? [String: Any] {
                try HanlinPhotosValidation.object(location, keys: ["latitude", "longitude", "altitude", "horizontalAccuracy", "verticalAccuracy", "timestamp"])
            }
        }
        if let options = object["imageOptions"] as? [String: Any] {
            try HanlinPhotosValidation.object(options, keys: HanlinPhotosImageOptions.keys)
            if let crop = options["crop"] as? [String: Any] {
                try HanlinPhotosValidation.object(crop, keys: ["x", "y", "width", "height"])
            }
        }
        if let resource = object["resource"] as? [String: Any] {
            try HanlinPhotosValidation.object(resource, keys: ["assetID", "index", "assetRevision", "type", "contentType", "filename"])
        }
        if let resources = object["resources"] as? [[String: Any]] {
            for resource in resources { try HanlinPhotosValidation.object(resource, keys: ["type", "filename", "contentType"]) }
        }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate(externalInputCount: externalInputCount, inputBudget: inputBudget)
        return result
    }

    public func validate(externalInputCount: Int = 0) throws {
        try validate(externalInputCount: externalInputCount, inputBudget: .standard)
    }

    public func validate(externalInputCount: Int = 0, inputBudget: HanlinAppleMediaInputBudget) throws {
        let inlineBytes = try HanlinApplePhotosInputAdmission.validateSourceValues(self,
            externalInputCount: externalInputCount, inputBudget: inputBudget)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let encoded = try encoder.encode(self)
        try inputBudget.validateSerializedRequestByteCount(encoded.count, inlineEncodedByteCount: inlineBytes)
        let object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        try HanlinPhotosValidation.object(object, keys: operation.requestKeys)
        guard externalInputCount >= 0 else { throw HanlinPhotosValidation.invalid("negative_external_input_count") }
        for id in [assetID, albumID].compactMap({ $0 }) { try HanlinPhotosValidation.identifier(id) }
        try HanlinPhotosValidation.identifiers(assetIDs); try HanlinPhotosValidation.identifiers(albumIDs)
        try HanlinPhotosValidation.pagination(offset: offset, limit: limit)
        try query?.validate(); try fields?.validate()
        try imageOptions?.validate(imageData: operation == .imageData)
        if let albumTypes, Set(albumTypes).count != albumTypes.count { throw HanlinPhotosValidation.invalid("duplicate_album_types") }
        if let albumSubtype, albumSubtype < 0 { throw HanlinPhotosValidation.invalid("invalid_album_subtype") }
        if [.getAsset, .listResources, .image, .imageData].contains(operation), assetID == nil { throw HanlinPhotosValidation.invalid("asset_id_required") }
        if [.getAlbum, .renameAlbum, .addToAlbum, .removeFromAlbum, .reorderAlbum].contains(operation), albumID == nil { throw HanlinPhotosValidation.invalid("album_id_required") }
        if [.createAlbum, .renameAlbum].contains(operation), title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
            throw HanlinPhotosValidation.invalid("album_title_required")
        }
        if [.updateAssets, .revertAssets, .deleteAssets, .addToAlbum, .removeFromAlbum].contains(operation), assetIDs?.isEmpty != false {
            throw HanlinPhotosValidation.invalid("asset_ids_required")
        }
        if operation == .reorderAlbum && assetIDs == nil { throw HanlinPhotosValidation.invalid("complete_album_order_required") }
        if operation == .deleteAlbums && albumIDs?.isEmpty != false { throw HanlinPhotosValidation.invalid("album_ids_required") }
        if operation == .updateAssets && fields == nil { throw HanlinPhotosValidation.invalid("asset_fields_required") }
        if operation == .updateAssets && fields?.originalResourceChoice != nil {
            throw HanlinPhotosValidation.invalid("original_resource_choice_requires_explicit_revert_operation")
        }
        if let originalResourceChoice, !["raw", "compressed"].contains(originalResourceChoice) {
            throw HanlinPhotosValidation.invalid("invalid_original_resource_choice")
        }
        if operation == .readResource {
            guard let resource, resource.index > 0, resource.type > 0, resource.assetRevision.isFinite,
                  !resource.contentType.isEmpty else { throw HanlinPhotosValidation.invalid("native_resource_reference_required") }
            try HanlinPhotosValidation.identifier(resource.assetID)
        }
        if operation == .createAsset {
            guard let resources, !resources.isEmpty else { throw HanlinPhotosValidation.invalid("creation_resources_required") }
            let count = externalInputCount > 0 ? externalInputCount : inputsBase64?.count ?? 0
            guard count == resources.count, !(externalInputCount > 0 && inputsBase64 != nil) else {
                throw HanlinPhotosValidation.invalid("choose_exactly_one_input_source_per_resource")
            }
            if accessLevel == .addOnly && albumID != nil { throw HanlinPhotosValidation.invalid("album_membership_requires_read_write_access") }
            for resource in resources {
                guard resource.type > 0 else { throw HanlinPhotosValidation.invalid("invalid_resource_type") }
                if let filename = resource.filename, filename.isEmpty || filename.contains("/") || filename.contains("\\") || filename.contains("\0") {
                    throw HanlinPhotosValidation.invalid("resource_filename_must_be_a_name")
                }
                if let type = resource.contentType, type.isEmpty { throw HanlinPhotosValidation.invalid("empty_content_type") }
            }
            var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
            for value in inputsBase64 ?? [] { try admission.decodeInline(value) }
        } else if externalInputCount != 0 {
            throw HanlinPhotosValidation.invalid("external_inputs_not_applicable")
        }
        if operation == .changes {
            guard let changeTokenBase64, Data(base64Encoded: changeTokenBase64)?.isEmpty == false else {
                throw HanlinPhotosValidation.invalid("change_token_required")
            }
            if let objectTypes, objectTypes.isEmpty || Set(objectTypes).count != objectTypes.count ||
                !Set(objectTypes).isSubset(of: ["asset", "assetCollection", "collectionList"]) {
                throw HanlinPhotosValidation.invalid("invalid_change_object_types")
            }
        }
    }
}

public struct HanlinPhotosAsset: Codable, Sendable {
    public var id: String
    public var revision: Double
    public var mediaType: String
    public var mediaSubtypes: UInt
    public var sourceTypes: UInt
    public var contentType: String
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var creationDate: String?
    public var modificationDate: String?
    public var addedDate: String?
    public var duration: Double
    public var favorite: Bool
    public var hidden: Bool
    public var location: HanlinPhotosLocation?
    public var burstIdentifier: String?
    public var representsBurst: Bool
    public var burstSelectionTypes: UInt
    public var playbackStyle: Int
    public var playbackVariation: Int
    public var hasAdjustments: Bool
    public var adjustmentFormatIdentifier: String?
    public var adjustmentsState: Int
    public var adjustmentTimestamp: String?
    public var canEditProperties: Bool
    public var canEditContent: Bool
    public var canDelete: Bool
    public var rating: Int?
    public var originalResourceChoice: String?
    public var caption: String?
    public var originalFilename: String?
    public var keywords: [String]?
}
public struct HanlinPhotosAssetPage: Codable, Sendable {
    public var assets: [HanlinPhotosAsset]
    public var totalCount: Int
    public var offset: Int
    public var truncated: Bool
    public var inaccessibleAssetIDs: [String]
    public var inaccessibleAlbumIDs: [String]
}
public struct HanlinPhotosAlbum: Codable, Sendable {
    public var id: String
    public var title: String?
    public var type: String
    public var subtype: Int
    public var estimatedAssetCount: Int?
    public var assetCount: Int?
    public var startDate: String?
    public var endDate: String?
    public var localizedLocationNames: [String]
    public var canAdd: Bool
    public var canRemove: Bool
    public var canReorder: Bool
    public var canRename: Bool
    public var canDelete: Bool
}
public struct HanlinPhotosResource: Codable, Sendable {
    public var reference: HanlinPhotosResourceReference
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var byteCount: Int?
}
public struct HanlinPhotosArtifact: Codable, Sendable {
    public var assetID: String
    public var filename: String?
    public var contentType: String
    public var mimeType: String?
    public var dataBase64: String
    public var byteCount: Int
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var orientation: UInt32?
    public var metadataStripped: Bool
}
public struct HanlinPhotosChange: Codable, Sendable {
    public var changeTokenBase64: String
    public var objectType: String
    public var insertedIDs: [String]
    public var updatedIDs: [String]
    public var deletedIDs: [String]
}
public struct HanlinApplePhotosProgress: Codable, Sendable {
    public var operation: String
    public var assetID: String?
    public var fractionCompleted: Double?
    public var bytesReceived: Int?
    public init(operation: String, assetID: String? = nil, fractionCompleted: Double? = nil, bytesReceived: Int? = nil) {
        self.operation = operation; self.assetID = assetID; self.fractionCompleted = fractionCompleted; self.bytesReceived = bytesReceived
    }
}
public struct HanlinPhotosOperationResult: Codable, Sendable {
    public var operation: HanlinPhotosOperation
    public var authorizationStatus: String
    public var accessLevel: HanlinPhotosAccessLevel
    public var assets: [HanlinPhotosAsset] = []
    public var albums: [HanlinPhotosAlbum] = []
    public var resources: [HanlinPhotosResource] = []
    public var artifacts: [HanlinPhotosArtifact] = []
    public var changes: [HanlinPhotosChange] = []
    public var totalCount: Int?
    public var offset: Int?
    public var truncated: Bool?
    public var inaccessibleAssetIDs: [String] = []
    public var inaccessibleAlbumIDs: [String] = []
    public var changeTokenBase64: String?
    public var receipt: HanlinAppleMutationReceipt?
    public var warnings: [String] = []
    public init(operation: HanlinPhotosOperation, authorizationStatus: String, accessLevel: HanlinPhotosAccessLevel = .readWrite) {
        self.operation = operation; self.authorizationStatus = authorizationStatus; self.accessLevel = accessLevel
    }
}

public enum HanlinApplePhotosError: Error, LocalizedError, Sendable {
    case denied(String), missingUsageDescription(String), notFound(String), unavailable(String), unsupported(String), staleReference(String), nativeFailure(String)
    public var errorDescription: String? {
        switch self {
        case .denied(let state): "photos.permission_denied: \(state)"
        case .missingUsageDescription(let key): "photos.missing_usage_description: \(key)"
        case .notFound(let value): "photos.not_found_or_not_authorized: \(value)"
        case .unavailable(let reason): "photos.unavailable: \(reason)"
        case .unsupported(let reason): "photos.unsupported: \(reason)"
        case .staleReference(let value): "photos.resource_changed: \(value)"
        case .nativeFailure(let reason): "photos.native_failure: \(reason)"
        }
    }
}

enum HanlinPhotosValidation {
    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("photos:\(reason)") }
    static func identifier(_ value: String) throws {
        guard !value.isEmpty, !value.contains("\0") else { throw invalid("empty_or_invalid_identifier") }
    }
    static func identifiers(_ values: [String]?) throws {
        guard let values else { return }
        guard Set(values.map { Data($0.utf8) }).count == values.count else { throw invalid("duplicate_identifiers") }
        for value in values { try identifier(value) }
    }
    static func pagination(offset: Int?, limit: Int?) throws {
        guard offset.map({ $0 >= 0 }) ?? true, limit.map({ $0 > 0 }) ?? true else { throw invalid("invalid_pagination") }
    }
    static func date(_ value: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        guard let date = formatter.date(from: value) else { throw invalid("date_requires_rfc3339_with_timezone") }
        return date
    }
    static func dateRange(_ start: String?, _ end: String?) throws {
        let a = try start.map(date), b = try end.map(date)
        if let a, let b, a > b { throw invalid("reversed_date_range") }
    }
    static func object(_ value: [String: Any], keys: Set<String>) throws {
        guard Set(value.keys).isSubset(of: keys) else { throw invalid("unknown_or_inapplicable_fields") }
        func check(_ item: Any) throws {
            if item is NSNull { throw invalid("explicit_null_not_allowed") }
            if let object = item as? [String: Any] { for value in object.values { try check(value) } }
            if let array = item as? [Any] { for value in array { try check(value) } }
        }
        try check(value)
    }
}
