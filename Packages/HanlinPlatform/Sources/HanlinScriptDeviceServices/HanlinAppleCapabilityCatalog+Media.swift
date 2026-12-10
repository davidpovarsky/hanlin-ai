import Foundation

extension HanlinAppleCapabilityCatalog {
    static var mediaOperations: [HanlinAppleCapabilityDescriptor] {
        let decimal: [String: Any] = ["type": "string", "pattern": "^(0|-?[1-9][0-9]*)$",
            "description": "Canonical decimal Int64; strings preserve exact native coordinates through JavaScript."]
        let unsigned: [String: Any] = ["type": "string", "pattern": "^(0|[1-9][0-9]*)$"]
        let id: [String: Any] = ["type": "integer", "minimum": Int32.min, "maximum": Int32.max]
        let data: [String: Any] = ["type": "string", "contentEncoding": "base64"]
        let timeInput: [String: Any] = ["oneOf": [
            object(["seconds": number], required: ["seconds"]),
            object(["value": decimal, "timescale": ["type": "integer", "minimum": 1, "maximum": Int32.max]],
                   required: ["value", "timescale"])
        ]]
        let timeRangeInput = object(["start": ["$ref": "#/$defs/HanlinMediaTimeInput"],
                                     "duration": ["$ref": "#/$defs/HanlinMediaTimeInput"]], required: ["start", "duration"])
        let size = object(["width": ["type": "number", "exclusiveMinimum": 0],
                           "height": ["type": "number", "exclusiveMinimum": 0]], required: ["width", "height"])
        let affine = object(Dictionary(uniqueKeysWithValues: ["a", "b", "c", "d", "tx", "ty"].map { ($0, number) }),
                            required: ["a", "b", "c", "d", "tx", "ty"])
        let clip = object([
            "inputIndex": ["type": "integer", "minimum": 0],
            "sourceRange": ["$ref": "#/$defs/HanlinMediaTimeRangeInput"],
            "targetStart": ["$ref": "#/$defs/HanlinMediaTimeInput"],
            "targetDuration": ["$ref": "#/$defs/HanlinMediaTimeInput"],
            "trackIDs": ["type": "array", "items": id, "uniqueItems": true],
            "mediaTypes": ["type": "array", "items": ["type": "string", "minLength": 1]],
            "volume": ["type": "number", "minimum": 0, "maximum": 1],
            "transform": ["$ref": "#/$defs/HanlinMediaTransform"]
        ], required: ["inputIndex"])
        let metadataValues: [String: [String: Any]] = [
            "stringValue": string, "numberValue": number, "dateValue": ["type": "string", "format": "date-time"],
            "dataBase64": data
        ]
        let metadataInput: [String: Any] = ["oneOf": metadataValues.keys.sorted().map { selected -> [String: Any] in
            object([
                "identifier": ["type": "string", "pattern": "^[^/]+/[^/]+$"],
                selected: metadataValues[selected]!,
                "extendedLanguageTag": string, "localeIdentifier": string, "dataType": string
            ], required: ["identifier", selected])
        }]
        let time = object(["value": decimal, "timescale": ["type": "integer", "minimum": Int32.min, "maximum": Int32.max],
                           "epoch": decimal, "flags": ["type": "integer", "minimum": 0, "maximum": UInt32.max],
                           "kind": ["type": "string", "enum": ["numeric", "invalid", "indefinite", "positiveInfinity", "negativeInfinity", "unknown"]],
                           "seconds": number], required: ["value", "timescale", "epoch", "flags", "kind"])
        let range = object(["start": ["$ref": "#/$defs/HanlinMediaTime"],
                            "duration": ["$ref": "#/$defs/HanlinMediaTime"]], required: ["start", "duration"])
        let failure = object(["domain": string, "code": integer, "description": string], required: ["domain", "code", "description"])
        let asset = object([
            "duration": ["$ref": "#/$defs/HanlinMediaTime"], "playable": boolean, "readable": boolean,
            "exportable": boolean, "composable": boolean, "hasProtectedContent": boolean,
            "providesPreciseDurationAndTiming": boolean, "preferredRate": number, "preferredVolume": number,
            "preferredTransform": ["$ref": "#/$defs/HanlinMediaTransform"],
            "metadataFormats": ["type": "array", "items": string], "trackCount": ["type": "integer", "minimum": 0],
            "trackGroups": ["type": "array", "items": ["type": "array", "items": id]]
        ], required: ["duration", "playable", "readable", "exportable", "composable", "hasProtectedContent",
            "providesPreciseDurationAndTiming", "preferredRate", "preferredVolume", "preferredTransform", "metadataFormats", "trackCount", "trackGroups"])
        let format = object([
            "mediaType": string, "mediaSubType": string, "audioSampleRate": number,
            "audioChannels": integer, "audioBitsPerChannel": integer, "audioBytesPerFrame": integer, "audioFormatFlags": integer,
            "videoWidth": integer, "videoHeight": integer, "extensionsJSON": string, "extensionsDescription": string
        ], required: ["mediaType", "mediaSubType"])
        let track = object([
            "id": id, "mediaType": string, "timeRange": ["$ref": "#/$defs/HanlinMediaTimeRange"],
            "enabled": boolean, "playable": boolean, "decodable": boolean, "selfContained": boolean,
            "totalSampleDataLength": decimal, "naturalTimeScale": integer, "estimatedDataRate": number,
            "languageCode": string, "extendedLanguageTag": string,
            "naturalSize": object(["width": number, "height": number], required: ["width", "height"]),
            "preferredTransform": ["$ref": "#/$defs/HanlinMediaTransform"], "nominalFrameRate": number,
            "minFrameDuration": ["$ref": "#/$defs/HanlinMediaTime"], "preferredVolume": number,
            "formats": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaFormatDescription"]]
        ], required: ["id", "mediaType", "timeRange", "enabled", "playable", "decodable", "selfContained",
            "totalSampleDataLength", "naturalTimeScale", "estimatedDataRate", "formats"])
        let metadata = object([
            "format": string, "identifier": string, "commonKey": string, "keySpace": string, "keyDescription": string,
            "dataType": string, "localeIdentifier": string, "extendedLanguageTag": string,
            "time": ["$ref": "#/$defs/HanlinMediaTime"], "duration": ["$ref": "#/$defs/HanlinMediaTime"],
            "stringValue": string, "numberString": string, "numberObjCType": string, "dateValue": ["type": "string", "format": "date-time"],
            "dataBase64": data, "binaryByteCount": unsigned, "valueDescription": string
        ], required: ["time", "duration"])
        let capabilities = object([
            "presetName": string, "fileTypes": ["type": "array", "items": string],
            "estimatedOutputFileLengthBytes": decimal, "estimatedMaximumDuration": ["$ref": "#/$defs/HanlinMediaTime"],
            "estimateFailure": ["$ref": "#/$defs/HanlinMediaFailure"]
        ], required: ["presetName", "fileTypes"])
        let frame = object([
            "requestIndex": ["type": "integer", "minimum": 0], "requestedTime": ["$ref": "#/$defs/HanlinMediaTime"],
            "actualTime": ["$ref": "#/$defs/HanlinMediaTime"], "outputMode": ["type": "string", "enum": ["file", "inline"]],
            "committed": boolean, "byteCount": unsigned, "sha256": string, "fileExtension": string,
            "contentType": string, "width": ["type": "integer", "minimum": 1], "height": ["type": "integer", "minimum": 1],
            "bitsPerComponent": ["type": "integer", "minimum": 1], "data": data,
            "failure": ["$ref": "#/$defs/HanlinMediaFailure"]
        ], required: ["requestIndex", "requestedTime", "outputMode", "committed"])
        let receipt = object([
            "committed": boolean, "outputMode": ["type": "string", "enum": ["file", "inline"]],
            "fileType": string, "contentType": string, "fileExtension": string,
            "byteCount": unsigned, "sha256": string, "presetName": string,
            "duration": ["$ref": "#/$defs/HanlinMediaTime"], "data": data
        ], required: ["committed", "outputMode", "fileType", "contentType", "byteCount", "sha256", "presetName", "duration"])
        let progress = object([
            "stage": string, "completedUnitCount": ["type": "integer", "minimum": 0],
            "totalUnitCount": ["type": "integer", "minimum": 0], "fractionCompleted": number,
            "frame": ["$ref": "#/$defs/HanlinMediaFrame"]
        ], required: ["stage"])
        let definitions: [String: Any] = [
            "HanlinMediaTimeInput": timeInput, "HanlinMediaTimeRangeInput": timeRangeInput,
            "HanlinMediaSize": size, "HanlinMediaTransform": affine, "HanlinMediaCompositionClip": clip,
            "HanlinMediaMetadataInput": metadataInput, "HanlinMediaTime": time, "HanlinMediaTimeRange": range,
            "HanlinMediaFailure": failure, "HanlinMediaAssetInfo": asset, "HanlinMediaFormatDescription": format,
            "HanlinMediaTrack": track, "HanlinMediaMetadata": metadata, "HanlinMediaExportCapability": capabilities,
            "HanlinMediaFrame": frame, "HanlinMediaExportReceipt": receipt, "HanlinMediaProgress": progress
        ]
        var response = object([
            "operation": string, "completionStatus": ["type": "string", "enum": ["completed", "partial", "failed", "cancelled"]],
            "cancelled": boolean, "requestedFrameCount": ["type": "integer", "minimum": 1],
            "asset": ["$ref": "#/$defs/HanlinMediaAssetInfo"],
            "metadata": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaMetadata"]],
            "tracks": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaTrack"]],
            "exportCapabilities": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaExportCapability"]],
            "frames": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaFrame"]],
            "export": ["$ref": "#/$defs/HanlinMediaExportReceipt"], "warnings": ["type": "array", "items": string]
        ], required: ["operation", "completionStatus", "cancelled", "metadata", "tracks", "exportCapabilities", "frames", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "inputBase64": ["type": "array", "minItems": 1, "items": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
                "description": "Exactly one input set: encoded values or host-authorized Swift inputs. All operations except compose require one asset."],
            "preciseTiming": ["type": "boolean", "default": true],
            "trackIDs": ["type": "array", "items": id, "uniqueItems": true],
            "mediaTypes": ["type": "array", "items": ["type": "string", "minLength": 1],
                "description": "Exact AVMediaType.rawValue values, for example vide and soun. Omit for all; an empty array selects none."],
            "metadataFormats": ["type": "array", "items": ["type": "string", "minLength": 1]],
            "metadataIdentifiers": ["type": "array", "items": ["type": "string", "minLength": 1]],
            "preferredLanguages": ["type": "array", "items": ["type": "string", "minLength": 1]],
            "includeBinaryMetadata": ["type": "boolean", "default": false],
            "presetName": ["type": "string", "minLength": 1],
            "fileType": ["type": "string", "minLength": 1,
                "description": "Native AVFileType.rawValue. Runtime compatibility is checked on this actual asset and preset."],
            "timeRange": ["$ref": "#/$defs/HanlinMediaTimeRangeInput"],
            "fileLengthLimitBytes": ["type": "string", "pattern": "^(0|[1-9][0-9]*)$",
                "description": "Native Int64 approximate export bound. Zero is native unbounded. AVFoundation may exceed it; actual output byte count is always returned."],
            "optimizeForNetworkUse": boolean, "allowsParallelizedExport": ["type": "boolean",
                "description": "Native macOS-only property. An explicit value on iOS is rejected before input access."],
            "multiplePasses": boolean,
            "metadataPolicy": ["type": "string", "enum": ["preserve", "removeAll", "removeUserData", "replace", "merge"], "default": "preserve"],
            "metadata": ["type": "array", "items": ["$ref": "#/$defs/HanlinMediaMetadataInput"]],
            "audioTimePitchAlgorithm": ["type": "string", "enum": ["spectral", "timeDomain", "varispeed"]],
            "audioTrackGroupHandling": ["type": "string", "enum": ["defaultHandling", "preserveAlternateTracks"]],
            "progressIntervalSeconds": ["type": "number", "exclusiveMinimum": 0,
                "default": NSDecimalNumber(mantissa: 1, exponent: -1, isNegative: false)],
            "includeEstimates": ["type": "boolean", "default": false],
            "outputMode": ["type": "string", "enum": ["file", "inline"], "default": "file",
                "description": "File requires a new original-host destination, or exactly one typed frame destination per requested time. Inline explicitly returns encoded Data/base64."],
            "times": ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/HanlinMediaTimeInput"]],
            "toleranceBefore": ["$ref": "#/$defs/HanlinMediaTimeInput"],
            "toleranceAfter": ["$ref": "#/$defs/HanlinMediaTimeInput"],
            "maximumSize": ["$ref": "#/$defs/HanlinMediaSize"],
            "applyPreferredTransform": ["type": "boolean", "default": true],
            "apertureMode": ["type": "string", "enum": ["cleanAperture", "productionAperture", "encodedPixels"]],
            "dynamicRangePolicy": ["type": "string", "enum": ["forceSDR", "matchSource"]],
            "imageEncoding": ["type": "string", "enum": ["png", "jpeg", "heic"], "default": "png"],
            "imageQuality": ["type": "number", "minimum": 0, "maximum": 1,
                "description": "Native lossy quality for JPEG/HEIC only; PNG rejects this parameter."],
            "clips": ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/HanlinMediaCompositionClip"]],
            "renderSize": ["$ref": "#/$defs/HanlinMediaSize"],
            "frameDuration": ["$ref": "#/$defs/HanlinMediaTimeInput"]
        ]
        let titles: [HanlinMediaOperation: (String, String)] = [
            .inspectAsset: ("Inspect an audiovisual asset", "בדיקת מאפייני קובץ שמע או וידאו"),
            .readMetadata: ("Read native media metadata", "קריאת מטא־נתונים של מדיה"),
            .listTracks: ("Inspect media tracks and codec formats", "בדיקת ערוצים ופורמטים של מדיה"),
            .exportCapabilities: ("Discover actual export compatibility", "גילוי אפשרויות ייצוא נתמכות בפועל"),
            .extractFrames: ("Extract native video frames", "חילוץ פריימים מווידאו"),
            .exportAsset: ("Trim, convert and export media", "חיתוך, המרה וייצוא מדיה"),
            .extractAudio: ("Extract selected audio tracks", "חילוץ ערוצי שמע נבחרים"),
            .compose: ("Compose media clips with native timing and transforms", "הרכבת מקטעי מדיה עם תזמון ועיבוד מקוריים")
        ]
        return HanlinMediaOperation.allCases.map { operation in
            var fields = properties.filter { operation.requestKeys.contains($0.key) }
            fields["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation == .extractFrames { required.append("times") }
            if operation == .compose { required.append("clips") }
            var request = object(fields, required: required); request["$defs"] = definitions
            if fields["metadata"] != nil {
                request["if"] = [
                    "properties": ["metadataPolicy": ["enum": ["replace", "merge"]]],
                    "required": ["metadataPolicy"]
                ]
                request["then"] = ["required": ["metadata"]]
                request["else"] = ["not": ["required": ["metadata"]]]
            }
            let title = titles[operation]!
            var entry = descriptor(operationID: "media." + operation.rawValue, family: "media",
                framework: "AVFoundation", english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleMediaService.execute(_: HanlinMediaRequest, inputs: [HanlinAppleResourceInput], outputURL: URL?, frameOutputURLs: [URL], progress: ProgressHandler?) async throws -> HanlinMediaResult",
                sourceFile: "HanlinAppleMediaService.swift",
                sideEffect: operation.writesOutput || operation == .extractFrames ? "writeNewAuthorizedFiles" : "read",
                requiresPermission: false, limitations: [
                    "Authorized inputs use the existing coordinated, immutable file snapshot primitive. AVURLAsset forbids references outside the supplied container; independently authorized sources can be composed explicitly. The service never resolves arbitrary JSON URLs, requests broad file access, captures audio/video, or creates an engine or artifact store.",
                    "File is the output default. The original host supplies new typed destinations and registers receipts. Existing files, including a concurrent creator, are never replaced. Export publication uses an exclusive native rename after verification.",
                    "Frame file destinations correspond exactly to requestIndex and times. File results/progress contain hashes, sizes and image properties without encoded image Data; only the current frame is retained while encoding. Inline is an explicit caller choice.",
                    "Native exact rational CMTime inputs use decimal Int64 strings and Int32 scales. Outputs preserve invalid, indefinite and infinity kinds without emitting nonfinite JSON. Actual frame time is distinct from requested time.",
                    "Export presets, file types, codec support, native sizes, DRM and resource availability are evaluated on the actual input and system. The service adds no file-size, duration, frame-count, clip-count or parallelism quota.",
                    "A native fileLengthLimit is approximate, as documented by Apple. The receipt reports actual bytes and warns when that requested native bound is exceeded.",
                    "Composition uses AVMutableComposition tracks, CoreMedia time mapping, native AVAudioMix and AVVideoComposition.Configuration. Omitted targetStart appends after the current end; explicit starts permit overlaps and gaps. Missing track portions remain empty.",
                    "Composed/extracted container metadata originates from the first clip's source. preserve uses native metadata; merge replaces matching identifiers; removeUserData applies Apple's forSharing filter. Native containers can translate or omit unsupported metadata.",
                    "Passthrough does not render video composition or apply audio mix; incompatible explicit processing settings fail. Alternate-audio-track preservation cannot be combined with audio mix, following Apple's native exception contract.",
                    "allowsParallelizedExport is a real macOS-only API, not a cross-platform promise. Unsupported explicit use on iOS fails before input access. Pixel and time representability remain native system constraints.",
                    "Frame generation reports actual per-index failures. A batch can be partial or failed; it never labels a missing image as success. Native preferred-transform rotation support and chosen ImageIO encoder determine actual dimensions/bit depth."
                ])
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "native export state and progress; per-index frame or composition progress; explicit cancellation/partial failure",
                "result": "existing native media preview, timeline, stream metadata and retained-file frame gallery",
                "composer": "authorized inputs and new output destinations; clip times, tracks, format, export preset and native quality options",
                "open": "open the original host's verified output artifact with native preview/share services; no invented app URL"
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/avfoundation/avasset",
                "https://developer.apple.com/documentation/avfoundation/avassetexportsession",
                "https://developer.apple.com/documentation/avfoundation/avassetimagegenerator",
                "https://developer.apple.com/documentation/avfoundation/avmutablecomposition",
                "https://developer.apple.com/documentation/avfoundation/avvideocomposition/configuration",
                "https://developer.apple.com/documentation/avfoundation/retrieving-media-metadata",
                "https://developer.apple.com/documentation/coremedia/cmtimemapdurationfromrangetorange(_:fromrange:torange:)"
            ]
            entry.errorSemantics = [
                "Unknown fields, explicit nulls, ambiguous input sets, invalid native times, duplicate track IDs and malformed typed metadata fail before native execution.",
                "Cancellation before output publication throws and removes call-owned staging. A completed exclusive file commit is acknowledged even if cancellation arrives later.",
                "A frame batch canceled after publishing files returns completionStatus:cancelled, cancelled:true and exactly the observed completed/failed frame entries. Later indices were not completed and are never replayed by this service.",
                "Frame generation failures retain native NSError domain/code/description per requestIndex. File output errors are explicit per-index failures, with committed:false. Native export/asset failures throw.",
                "The host continues to enforce caller, profile, workspace and artifact authorization. Catalog discovery neither grants a file capability nor verifies arbitrary media."
            ]
            var example = "var request = HanlinMediaRequest(operation: ." + String(describing: operation) + ")\n"
            switch operation {
            case .inspectAsset, .readMetadata, .listTracks, .exportCapabilities:
                example += "let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(authorizedMediaURL)])"
            case .extractFrames:
                example += "request.times = [.init(value: 1, timescale: 2), .init(value: 3, timescale: 2)]\n"
                example += "let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(authorizedMediaURL)], frameOutputURLs: [newAuthorizedFirstImageURL, newAuthorizedSecondImageURL])"
            case .exportAsset, .extractAudio:
                example += "request.timeRange = .init(start: .init(seconds: 2), duration: .init(seconds: 5))\n"
                example += "let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(authorizedMediaURL)], outputURL: newAuthorizedOutputURL)"
            case .compose:
                example += "request.clips = [.init(inputIndex: 0), .init(inputIndex: 1)]\n"
                example += "let result = try await HanlinAppleMediaService().execute(request, inputs: [.fileURL(firstAuthorizedURL), .fileURL(secondAuthorizedURL)], outputURL: newAuthorizedOutputURL)"
            }
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
