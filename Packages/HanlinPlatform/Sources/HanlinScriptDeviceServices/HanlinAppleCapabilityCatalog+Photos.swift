import Foundation

extension HanlinAppleCapabilityCatalog {
    static var photosOperations: [HanlinAppleCapabilityDescriptor] {
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let strings: [String: Any] = ["type": "array", "items": string]
        let ids: [String: Any] = ["type": "array", "uniqueItems": true, "items": nonempty]
        let positive: [String: Any] = ["type": "integer", "minimum": 1]
        let nonnegative: [String: Any] = ["type": "integer", "minimum": 0]
        let date: [String: Any] = ["type": "string", "format": "date-time", "description": "RFC3339 timestamp with explicit timezone."]
        func ref(_ name: String) -> [String: Any] { ["$ref": "#/$defs/" + name] }
        func array(_ name: String) -> [String: Any] { ["type": "array", "items": ref(name)] }
        func enumeration(_ values: [String]) -> [String: Any] { ["type": "string", "enum": values] }
        let location = object(["latitude": ["type": "number", "minimum": -90, "maximum": 90],
            "longitude": ["type": "number", "minimum": -180, "maximum": 180], "altitude": number,
            "horizontalAccuracy": number, "verticalAccuracy": number, "timestamp": date], required: ["latitude", "longitude"])
        let resourceReference = object([
            "assetID": nonempty, "index": positive, "assetRevision": number,
            "type": positive, "contentType": nonempty, "filename": string
        ], required: ["assetID", "index", "assetRevision", "type", "contentType"])
        let query = object([
            "assetIDs": ids, "albumIDs": ids,
            "mediaTypes": ["type": "array", "uniqueItems": true, "items": enumeration(HanlinPhotosMediaType.allCases.map(\.rawValue))],
            "subtypeMask": nonnegative,
            "sourceTypes": ["type": "array", "uniqueItems": true, "items": enumeration(HanlinPhotosSourceType.allCases.map(\.rawValue))],
            "favorite": boolean, "hidden": boolean, "includeHidden": boolean, "includeAllBurstAssets": boolean,
            "burstIdentifier": nonempty, "creationStart": date, "creationEnd": date,
            "modificationStart": date, "modificationEnd": date,
            "minimumDuration": ["type": "number", "minimum": 0], "maximumDuration": ["type": "number", "minimum": 0],
            "minimumPixelWidth": nonnegative, "minimumPixelHeight": nonnegative,
            "maximumPixelWidth": nonnegative, "maximumPixelHeight": nonnegative,
            "sort": array("HanlinPhotosSort"), "offset": nonnegative, "limit": positive, "includeExtendedMetadata": boolean
        ])
        var fields = object([
            "creationDate": date, "location": ref("HanlinPhotosLocation"), "favorite": boolean, "hidden": boolean,
            "rating": ["type": "integer", "minimum": 0, "maximum": 5], "caption": string,
            "keywordsToAdd": ["type": "array", "minItems": 1, "uniqueItems": true, "items": nonempty],
            "keywordsToRemove": ["type": "array", "minItems": 1, "uniqueItems": true, "items": nonempty],
            "livePhotoVideoPlaybackEnabled": boolean, "originalResourceChoice": enumeration(["compressed", "raw"]),
            "clearFields": ["type": "array", "uniqueItems": true, "items": enumeration(["creationDate", "location", "caption"])]
        ])
        fields["minProperties"] = 1
        let imageOptions = object([
            "width": positive, "height": positive, "contentMode": enumeration(HanlinPhotosImageContentMode.allCases.map(\.rawValue)),
            "version": enumeration(HanlinPhotosImageVersion.allCases.map(\.rawValue)),
            "crop": ref("HanlinPhotosCrop"), "networkAccessAllowed": ["type": "boolean", "default": false],
            "format": ["type": "string", "enum": HanlinPhotosImageFormat.allCases.map(\.rawValue), "default": "jpeg"],
            "compressionQuality": ["type": "number", "minimum": 0, "maximum": 1,
                "default": NSDecimalNumber(mantissa: 85, exponent: -2, isNegative: false)],
            "preferHDR": boolean, "targetHDRHeadroom": ["type": "number", "description": "Native headroom: zero (unknown) or at least one."]
        ])
        var assetProperties: [String: Any] = [
            "id": string, "revision": number, "mediaType": string, "mediaSubtypes": integer, "sourceTypes": integer,
            "contentType": string, "pixelWidth": integer, "pixelHeight": integer,
            "creationDate": date, "modificationDate": date, "addedDate": date, "duration": number,
            "favorite": boolean, "hidden": boolean, "location": ref("HanlinPhotosLocation"),
            "burstIdentifier": string, "representsBurst": boolean, "burstSelectionTypes": integer,
            "playbackStyle": integer, "playbackVariation": integer, "hasAdjustments": boolean,
            "adjustmentFormatIdentifier": string, "adjustmentsState": integer, "adjustmentTimestamp": date,
            "canEditProperties": boolean, "canEditContent": boolean, "canDelete": boolean,
            "rating": integer, "originalResourceChoice": string, "caption": string, "originalFilename": string, "keywords": strings
        ]
        // The values above document Apple's actual metadata. Optional platform
        // 27 extensions remain omitted when the native API is unavailable.
        assetProperties["mediaType"] = enumeration(HanlinPhotosMediaType.allCases.map(\.rawValue))
        let definitions: [String: Any] = [
            "HanlinPhotosLocation": location,
            "HanlinPhotosSort": object(["key": enumeration(HanlinPhotosSortKey.allCases.map(\.rawValue)), "ascending": boolean], required: ["key", "ascending"]),
            "HanlinPhotosQuery": query,
            "HanlinPhotosAssetFields": fields,
            "HanlinPhotosCrop": object([
                "x": ["type": "number", "minimum": 0, "maximum": 1], "y": ["type": "number", "minimum": 0, "maximum": 1],
                "width": ["type": "number", "exclusiveMinimum": 0, "maximum": 1],
                "height": ["type": "number", "exclusiveMinimum": 0, "maximum": 1]
            ], required: ["x", "y", "width", "height"]),
            "HanlinPhotosImageOptions": imageOptions,
            "HanlinPhotosCreationResource": object(["type": positive, "filename": nonempty, "contentType": nonempty], required: ["type"]),
            "HanlinPhotosResourceReference": resourceReference,
            "HanlinPhotosResource": object(["reference": ref("HanlinPhotosResourceReference"), "pixelWidth": integer,
                "pixelHeight": integer, "byteCount": integer], required: ["reference", "pixelWidth", "pixelHeight"]),
            "HanlinPhotosAsset": object(assetProperties, required: [
                "id", "revision", "mediaType", "mediaSubtypes", "sourceTypes", "contentType", "pixelWidth", "pixelHeight",
                "duration", "favorite", "hidden", "representsBurst", "burstSelectionTypes", "playbackStyle", "playbackVariation",
                "hasAdjustments", "adjustmentsState", "canEditProperties", "canEditContent", "canDelete"
            ]),
            "HanlinPhotosAlbum": object([
                "id": string, "title": string, "type": string, "subtype": integer,
                "estimatedAssetCount": integer, "assetCount": integer, "startDate": date, "endDate": date,
                "localizedLocationNames": strings, "canAdd": boolean, "canRemove": boolean,
                "canReorder": boolean, "canRename": boolean, "canDelete": boolean
            ], required: ["id", "type", "subtype", "localizedLocationNames", "canAdd", "canRemove", "canReorder", "canRename", "canDelete"]),
            "HanlinPhotosArtifact": object([
                "assetID": string, "filename": string, "contentType": string, "mimeType": string,
                "dataBase64": ["type": "string", "contentEncoding": "base64"], "byteCount": integer,
                "pixelWidth": integer, "pixelHeight": integer, "orientation": integer, "metadataStripped": boolean
            ], required: ["assetID", "contentType", "dataBase64", "byteCount", "metadataStripped"]),
            "HanlinPhotosChange": object([
                "changeTokenBase64": string, "objectType": string, "insertedIDs": strings, "updatedIDs": strings, "deletedIDs": strings
            ], required: ["changeTokenBase64", "objectType", "insertedIDs", "updatedIDs", "deletedIDs"]),
            "HanlinAppleMutationReceipt": object([
                "operationID": string, "ids": strings, "committed": boolean,
                "meaning": enumeration(HanlinAppleMutationReceipt.Meaning.allCases.map(\.rawValue))
            ], required: ["operationID", "ids", "committed", "meaning"])
        ]
        var response = object([
            "operation": enumeration(HanlinPhotosOperation.allCases.map(\.rawValue)), "authorizationStatus": string,
            "accessLevel": enumeration(HanlinPhotosAccessLevel.allCases.map(\.rawValue)),
            "assets": array("HanlinPhotosAsset"), "albums": array("HanlinPhotosAlbum"),
            "resources": array("HanlinPhotosResource"), "artifacts": array("HanlinPhotosArtifact"), "changes": array("HanlinPhotosChange"),
            "totalCount": integer, "offset": integer, "truncated": boolean,
            "inaccessibleAssetIDs": strings, "inaccessibleAlbumIDs": strings, "changeTokenBase64": string,
            "receipt": ref("HanlinAppleMutationReceipt"), "warnings": strings
        ], required: ["operation", "authorizationStatus", "accessLevel", "assets", "albums", "resources", "artifacts", "changes",
                      "inaccessibleAssetIDs", "inaccessibleAlbumIDs", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "accessLevel": ["type": "string", "enum": HanlinPhotosAccessLevel.allCases.map(\.rawValue), "default": "readWrite"],
            "query": ref("HanlinPhotosQuery"), "assetID": nonempty, "assetIDs": ids, "albumID": nonempty, "albumIDs": ids,
            "albumTypes": ["type": "array", "uniqueItems": true, "items": enumeration(HanlinPhotosAlbumType.allCases.map(\.rawValue))],
            "albumSubtype": nonnegative, "titleContains": string, "title": nonempty,
            "includeExtendedMetadata": boolean, "includeAssetCount": boolean, "offset": nonnegative, "limit": positive,
            "imageOptions": ref("HanlinPhotosImageOptions"), "resource": ref("HanlinPhotosResourceReference"),
            "networkAccessAllowed": ["type": "boolean", "default": false],
            "resources": ["type": "array", "minItems": 1, "items": ref("HanlinPhotosCreationResource")],
            "inputsBase64": ["type": "array", "minItems": 1, "items": ["type": "string", "minLength": 1, "contentEncoding": "base64"]],
            "fields": ref("HanlinPhotosAssetFields"), "originalResourceChoice": enumeration(["compressed", "raw"]),
            "changeTokenBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
            "objectTypes": ["type": "array", "minItems": 1, "uniqueItems": true, "items": enumeration(["asset", "assetCollection", "collectionList"])]
        ]
        let labels: [HanlinPhotosOperation: (String, String)] = [
            .authorizationStatus: ("Read full, limited or add-only Photos authorization", "בדיקת הרשאות תמונות מלאות, מוגבלות והוספה בלבד"),
            .requestAuthorization: ("Request a selected Photos access level", "בקשת הרשאה לרמת גישה נבחרת לתמונות"),
            .queryAssets: ("Query authorized photos and videos with filters, sorting and pagination", "חיפוש תמונות וסרטונים עם מסננים, מיון ודפדוף"),
            .getAsset: ("Read native asset metadata and editable capabilities", "קריאת פרטי מדיה ויכולות עריכה"),
            .listAlbums: ("List authorized user and smart albums", "רשימת אלבומים אישיים וחכמים"),
            .getAlbum: ("Read an album and its actual native permissions", "קריאת אלבום והרשאותיו המקוריות"),
            .listResources: ("List original, edited, RAW and Live Photo resources", "רשימת משאבי מקור, עריכה, RAW ותמונות חיות"),
            .image: ("Render an orientation-normalized JPEG or PNG without source metadata", "יצירת תמונת JPEG או PNG עם כיוון תקין וללא נתוני מקור"),
            .imageData: ("Read native image bytes, format and orientation", "קריאת נתוני תמונה מקוריים, פורמט וכיוון"),
            .readResource: ("Read an exact native resource with iCloud progress and cancellation", "קריאת משאב מדויק עם התקדמות וביטול iCloud"),
            .createAsset: ("Create a native asset from image, video or paired Live Photo resources", "יצירת מדיה מתמונה, סרטון או משאבי תמונה חיה"),
            .updateAssets: ("Atomically update asset metadata, ratings, keywords and visibility", "עדכון אטומי של פרטים, דירוג, מילות מפתח ונראות"),
            .revertAssets: ("Explicitly restore original asset content", "שחזור מפורש של תוכן המדיה המקורי"),
            .deleteAssets: ("Delete selected assets through the native Photos transaction", "מחיקת פריטי מדיה בתהליך המקורי"),
            .createAlbum: ("Create a user album with optional initial assets", "יצירת אלבום עם פריטי מדיה נבחרים"),
            .renameAlbum: ("Rename an editable native album", "שינוי שם אלבום הניתן לעריכה"),
            .deleteAlbums: ("Delete editable album containers", "מחיקת אלבומים הניתנים לעריכה"),
            .addToAlbum: ("Add authorized assets to an editable album", "הוספת מדיה מורשית לאלבום"),
            .removeFromAlbum: ("Remove album membership while retaining library assets", "הסרת מדיה מאלבום תוך שמירתה בספרייה"),
            .reorderAlbum: ("Replace an album's order using a complete current membership snapshot", "סידור אלבום לפי תמונת מצב מלאה של תכולתו"),
            .currentChangeToken: ("Capture a securely serializable native change token", "שמירת אסימון שינויים מקורי"),
            .changes: ("Read persistent Photos changes since a native token", "קריאת שינויים מתמשכים מאז אסימון קודם")
        ]
        return HanlinPhotosOperation.allCases.map { operation in
            var required: [String] = []
            switch operation {
            case .getAsset, .listResources, .image, .imageData: required = ["assetID"]
            case .getAlbum: required = ["albumID"]
            case .readResource: required = ["resource"]
            case .createAsset: required = ["resources"]
            case .updateAssets: required = ["assetIDs", "fields"]
            case .revertAssets, .deleteAssets: required = ["assetIDs"]
            case .createAlbum: required = ["title"]
            case .renameAlbum: required = ["albumID", "title"]
            case .deleteAlbums: required = ["albumIDs"]
            case .addToAlbum, .removeFromAlbum, .reorderAlbum: required = ["albumID", "assetIDs"]
            case .changes: required = ["changeTokenBase64"]
            default: break
            }
            var request = object(properties.filter { operation.requestKeys.contains($0.key) }, required: required)
            var requestDefinitions = definitions
            if operation == .imageData {
                requestDefinitions["HanlinPhotosImageOptions"] = object([
                    "version": enumeration(HanlinPhotosImageVersion.allCases.map(\.rawValue)),
                    "networkAccessAllowed": ["type": "boolean", "default": false], "preferHDR": boolean
                ])
            }
            request["$defs"] = requestDefinitions
            let label = labels[operation]!
            let example = photosExample(operation)
            let swift: String
            if operation == .changes {
                swift = "let token = try await HanlinApplePhotosService().execute(.init(operation: .currentChangeToken))\nvar request = HanlinPhotosOperationRequest(operation: .changes)\nrequest.changeTokenBase64 = token.changeTokenBase64\nlet result = try await HanlinApplePhotosService().execute(request)"
            } else if operation == .readResource {
                swift = "var list = HanlinPhotosOperationRequest(operation: .listResources)\nlist.assetID = authorizedAssetID\nlet resources = try await HanlinApplePhotosService().execute(list)\nguard let resource = resources.resources.first else { throw HanlinApplePhotosError.unavailable(\"asset_has_no_resources\") }\nvar request = HanlinPhotosOperationRequest(operation: .readResource)\nrequest.resource = resource.reference\nlet result = try await HanlinApplePhotosService().execute(request)"
            } else if operation == .createAsset {
                swift = "let request = try HanlinPhotosOperationRequest.decode(#\"\(example)\"#, externalInputCount: 1)\nlet result = try await HanlinApplePhotosService().execute(request, inputs: [.fileURL(authorizedImageURL)])"
            } else {
                swift = "let request = try HanlinPhotosOperationRequest.decode(#\"\(example)\"#)\nlet result = try await HanlinApplePhotosService().execute(request)"
            }
            var entry = descriptor(operationID: "photos." + operation.rawValue, family: "photos", framework: "Photos",
                english: label.0, hebrew: label.1, request: request, response: response,
                swiftSymbol: "HanlinApplePhotosService.execute(_:inputs:progress:)", sourceFile: "HanlinApplePhotosService.swift",
                sideEffect: operation.changesData ? "write" : operation == .requestAuthorization ? "requestPermission" : "read",
                usageDescriptions: operation == .requestAuthorization ? ["NSPhotoLibraryUsageDescription", "NSPhotoLibraryAddUsageDescription"] : [],
                requiresPermission: operation == .requestAuthorization,
                limitations: [
                    "OS limited access exposes only system-authorized assets. An explicit empty asset/album selection matches none; omitted scope uses only the OS-granted library.",
                    "The host must apply its existing caller/profile/grant policy before invoking this native service. SDK inputs are already-authorized bytes or files.",
                    "Native resource references include asset revision, index, type, content type and filename. Stale references fail instead of reading a different resource.",
                    "Network access is caller-controlled and defaults to false. iCloud progress is native; image/resource cancellation cancels the actual PhotoKit request.",
                    "photos.image is a normalized SDR preview with source EXIF/GPS stripped. image_data and read_resource retain the native resource bytes and metadata.",
                    "For large video/RAW resources, the Swift SDK streamResource(_:networkAccessAllowed:progress:receive:) helper writes to an authorized host sink without buffering the complete resource.",
                    "Mutation receipts are returned only after PhotoKit's transaction callback. Admitted transactions cannot be cancelled; a committed result must not be blindly retried.",
                    "Metadata ratings, captions, keywords and original-resource choices require OS27. Asset/query counts and dimensions have no service-imposed quotas.",
                    "Persistent native change tokens are library-specific and can expire. Errors require an explicit caller rescan; no changes are silently discarded.",
                    "Folder organization, content-editing adjustment pipelines, video playback objects and Photos UI are separate acceptance work and are not advertised as implemented operations here."
                ], examples: [.init(consumer: "swift", language: "swift", code: swift,
                    verification: "sourceReviewed; identifiers and authorizedImageURL are supplied by the host; native acceptance tracked separately")])
            entry.requiresForeground = operation == .requestAuthorization
            entry.presentation = [
                "activity": ["image", "image_data", "read_resource", "create_asset"].contains(operation.rawValue) ? "nativePhotoTransferProgress" : "nativePhotoLibraryOperation",
                "result": ["image", "image_data", "read_resource"].contains(operation.rawValue) ? "nativeMediaArtifact" : operation.changesData ? "nativeMutationReceipt" : "nativePhotosAssetsAlbumsResources",
                "composer": "photosOperationScopeFiltersAndResourceSelection",
                "nativeOpen": "hostPhotosUIOrAuthorizedPreviewRequired"
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/photos/phphotolibrary",
                "https://developer.apple.com/documentation/photos/phasset",
                "https://developer.apple.com/documentation/photos/phassetresourcemanager",
                "https://developer.apple.com/documentation/photos/phassetcreationrequest"
            ]
            return entry
        }
    }

    static func photosExample(_ operation: HanlinPhotosOperation) -> String {
        var value: [String: Any] = ["operation": operation.rawValue]
        switch operation {
        case .authorizationStatus, .requestAuthorization: value["accessLevel"] = "readWrite"
        case .queryAssets: value["query"] = ["mediaTypes": ["image"], "limit": 20, "sort": [["key": "creationDate", "ascending": false]]]
        case .getAsset, .listResources: value["assetID"] = "Photos-local-identifier"
        case .image: value.merge(["assetID": "Photos-local-identifier", "imageOptions": ["width": 1024, "height": 1024, "format": "jpeg", "networkAccessAllowed": false]]) { _, new in new }
        case .imageData: value.merge(["assetID": "Photos-local-identifier", "imageOptions": ["version": "original", "networkAccessAllowed": false]]) { _, new in new }
        case .listAlbums: value["albumTypes"] = ["album", "smartAlbum"]
        case .getAlbum: value["albumID"] = "Photos-album-identifier"
        case .readResource: value["resource"] = ["assetID": "Photos-local-identifier", "index": 1, "assetRevision": 0, "type": 1, "contentType": "public.jpeg"]
        case .createAsset: value["resources"] = [["type": 1, "filename": "image.jpg", "contentType": "public.jpeg"]]
        case .updateAssets: value.merge(["assetIDs": ["Photos-local-identifier"], "fields": ["favorite": true]]) { _, new in new }
        case .revertAssets, .deleteAssets: value["assetIDs"] = ["Photos-local-identifier"]
        case .createAlbum: value["title"] = "Hanlin"
        case .renameAlbum: value.merge(["albumID": "Photos-album-identifier", "title": "Hanlin"]) { _, new in new }
        case .deleteAlbums: value["albumIDs"] = ["Photos-album-identifier"]
        case .addToAlbum, .removeFromAlbum, .reorderAlbum:
            value.merge(["albumID": "Photos-album-identifier", "assetIDs": ["Photos-local-identifier"]]) { _, new in new }
        case .currentChangeToken: break
        case .changes: value["changeTokenBase64"] = "TmF0aXZlLXRva2VuLWZyb20tY3VycmVudF9jaGFuZ2VfdG9rZW4="
        }
        let data = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}
