import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Additive original-Media descriptors. The original registration owner must
    /// explicitly compose these entries; this property creates no new registry.
    public static var mediaVideoCodecOperations: [HanlinAppleCapabilityDescriptor] {
        let limits = HanlinMediaVideoCodecLimits.standard
        let uint32: [String: Any] = ["type": "integer", "minimum": 0, "maximum": UInt32.max]
        let count: [String: Any] = ["type": "integer", "minimum": 0, "maximum": limits.maximumNativeEntries]
        let strings: [String: Any] = ["type": "array", "items": string, "maxItems": limits.maximumNativeEntries]
        let nativeNumber = object([
            "numberString": ["type": "string", "minLength": 1,
                "description": "The exact NSNumber.stringValue, including UInt64 values and native non-finite spellings. It must not be parsed through a JSON/JavaScript double to recover an integer."],
            "numberObjCType": ["type": "string", "minLength": 1]
        ], required: ["numberString", "numberObjCType"])
        let scalar: [String: Any] = ["oneOf": [
            object(["kind": ["type": "string", "const": "string"], "stringValue": string], required: ["kind", "stringValue"]),
            object(["kind": ["type": "string", "const": "boolean"], "booleanValue": boolean], required: ["kind", "booleanValue"]),
            object(["kind": ["type": "string", "const": "number"],
                "number": ["$ref": "#/$defs/HanlinMediaVideoNativeNumber"]], required: ["kind", "number"]),
            object(["kind": ["type": "string", "const": "unsupported"],
                "unsupportedNativeTypeID": ["type": "string", "pattern": "^(0|[1-9][0-9]*)$"]],
                required: ["kind", "unsupportedNativeTypeID"])
        ]]
        let encoder = object([
            "codecType": uint32, "fourCC": string, "encoderID": ["type": "string", "minLength": 1],
            "codecName": string, "encoderName": string, "displayName": string,
            "gpuRegistryID": ["$ref": "#/$defs/HanlinMediaVideoNativeNumber"],
            "performanceRating": ["$ref": "#/$defs/HanlinMediaVideoNativeNumber"],
            "qualityRating": ["$ref": "#/$defs/HanlinMediaVideoNativeNumber"],
            "hardwareAccelerated": boolean, "hasInstanceLimit": boolean,
            "supportsFrameReordering": boolean, "supportedSelectionPropertyKeys": strings,
            "unprojectedNativeKeys": strings
        ], required: ["codecType", "encoderID", "unprojectedNativeKeys"])
        let property = object([
            "key": string, "nativeType": string, "readWriteStatus": string,
            "shouldBeSerialized": boolean,
            "minimum": ["$ref": "#/$defs/HanlinMediaVideoCodecValue"],
            "maximum": ["$ref": "#/$defs/HanlinMediaVideoCodecValue"],
            "supportedValues": ["type": "array", "maxItems": limits.maximumPropertyValues,
                "items": ["$ref": "#/$defs/HanlinMediaVideoCodecValue"]],
            "documentation": ["type": "string", "description": "Original Apple developer-level documentation, not user-facing help or a supported-value guarantee."],
            "unprojectedNativeKeys": strings
        ], required: ["key", "unprojectedNativeKeys"])
        let properties = object([
            "codecType": uint32, "fourCC": string,
            "width": ["type": "integer", "minimum": 1, "maximum": limits.maximumDimension],
            "height": ["type": "integer", "minimum": 1, "maximum": limits.maximumDimension],
            "requestedEncoderID": string, "selectedEncoderID": string, "nativePropertyCount": count,
            "properties": ["type": "array", "maxItems": limits.maximumResults,
                "items": ["$ref": "#/$defs/HanlinMediaVideoEncoderProperty"]], "truncated": boolean
        ], required: ["codecType", "width", "height", "nativePropertyCount", "properties", "truncated"])
        let hardware = object(["codecType": uint32, "fourCC": string, "hardwareDecodeSupported": boolean],
            required: ["codecType", "hardwareDecodeSupported"])
        let definitions: [String: Any] = [
            "HanlinMediaVideoNativeNumber": nativeNumber, "HanlinMediaVideoCodecValue": scalar,
            "HanlinMediaVideoEncoder": encoder, "HanlinMediaVideoEncoderProperty": property,
            "HanlinMediaVideoEncoderProperties": properties, "HanlinMediaVideoHardwareDecode": hardware
        ]
        let fields: [String: Any] = [
            "includeStandardDefinitionDVEncoders": ["type": "boolean",
                "description": "Passes Apple's original optional include-DV flag. Omission preserves the native default."],
            "maximumResults": ["type": "integer", "minimum": 1, "maximum": limits.maximumResults, "default": 128],
            "codecType": uint32,
            "codecTypes": ["type": "array", "minItems": 1, "maxItems": limits.maximumCodecTypes,
                "uniqueItems": true, "items": uint32],
            "width": ["type": "integer", "minimum": 1, "maximum": limits.maximumDimension],
            "height": ["type": "integer", "minimum": 1, "maximum": limits.maximumDimension],
            "encoderID": ["type": "string", "minLength": 1, "maxLength": limits.maximumStringUTF8Bytes,
                "description": "An explicit native encoder identifier. The service separately bounds its UTF-8 bytes and does not substitute a different encoder."]
        ]
        return HanlinMediaVideoCodecOperation.allCases.map { operation in
            var requestFields = fields.filter { operation.requestKeys.contains($0.key) }
            requestFields["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            var responseFields: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue],
                "warnings": ["type": "array", "items": string]]
            var responseRequired = ["operation", "warnings"]
            let english: String, hebrew: String, example: String
            switch operation {
            case .encoders:
                english = "List native video encoders"; hebrew = "רשימת מקודדי הווידאו המקוריים"
                responseFields["encoders"] = ["type": "array", "maxItems": limits.maximumResults,
                    "items": ["$ref": "#/$defs/HanlinMediaVideoEncoder"]]
                responseFields["nativeEncoderCount"] = count; responseFields["encodersTruncated"] = boolean
                responseRequired += ["encoders", "nativeEncoderCount", "encodersTruncated"]
                example = "let result = try await HanlinAppleMediaService().executeVideoCodec(.init(operation: .encoders))"
            case .encoderProperties:
                english = "Inspect native encoder properties for a codec and size"; hebrew = "בדיקת מאפייני מקודד מקוריים לפי פורמט וגודל"
                required += ["codecType", "width", "height"]
                responseFields["encoderProperties"] = ["$ref": "#/$defs/HanlinMediaVideoEncoderProperties"]
                responseRequired += ["encoderProperties"]
                example = "var request = HanlinMediaVideoCodecRequest(operation: .encoderProperties)\nrequest.codecType = kCMVideoCodecType_H264\nrequest.width = 64\nrequest.height = 64\nlet result = try await HanlinAppleMediaService().executeVideoCodec(request)"
            case .hardwareDecode:
                english = "Query native hardware video decoding support"; hebrew = "בדיקת תמיכת חומרה בפענוח וידאו"
                required += ["codecTypes"]
                responseFields["hardwareDecode"] = ["type": "array", "minItems": 1,
                    "maxItems": limits.maximumCodecTypes, "items": ["$ref": "#/$defs/HanlinMediaVideoHardwareDecode"]]
                responseRequired += ["hardwareDecode"]
                example = "var request = HanlinMediaVideoCodecRequest(operation: .hardwareDecode)\nrequest.codecTypes = [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC]\nlet result = try await HanlinAppleMediaService().executeVideoCodec(request)"
            }
            var request = object(requestFields, required: required)
            request["$defs"] = definitions
            var response = object(responseFields, required: responseRequired); response["$defs"] = definitions
            var entry = descriptor(operationID: "media." + operation.rawValue, family: "media", framework: "VideoToolbox",
                english: english, hebrew: hebrew, request: request, response: response,
                swiftSymbol: "HanlinAppleMediaService.executeVideoCodec(_: HanlinMediaVideoCodecRequest, limits: HanlinMediaVideoCodecLimits) async throws -> HanlinMediaVideoCodecResult",
                sourceFile: "HanlinAppleMediaService+VideoCodec.swift", sideEffect: "read",
                limitations: [
                    "Calls only VTCopyVideoEncoderList, VTCopySupportedPropertyDictionaryForEncoder and VTIsHardwareDecodeSupported. No compression/decompression session, frame conversion, capture, playback, input file, output file or alternative media engine is created.",
                    "These are actual system metadata observations, not proof that a particular file can be encoded, muxed or played. Hardware support does not reserve capacity or guarantee current resources; false does not rule out a software decoder.",
                    "The original optional include-DV flag is omitted unless explicitly supplied. Encoder identity and optional metadata come from the native result. Missing Boolean values remain absent rather than becoming false or an inferred default.",
                    "Property queries require an explicit UInt32 codec and positive size. The standard 8192 dimension and 33554432 pixel ceilings are trusted caller admission policy, not promised native support. Only an optional exact encoderID selector is exposed.",
                    "UInt32 codec values are authoritative; fourCC is included only when all four bytes are printable ASCII. Native numbers retain NSNumber.stringValue and objCType, including UInt64 GPU identifiers beyond JavaScript's exact numeric range.",
                    "Property dictionaries project documented scalar fields. Unknown keys remain explicitly unprojected; unsupported value types carry a native CF type ID. Selection-property values are not fabricated from their key list. Apple documentation is for developers.",
                    "Requests are limited to 65536 UTF-8 bytes before Data/JSON. Lists, strings and typed inputs are bounded before serialization; exact per-operation keys reject null, foreign fields and serialized authority. Trusted Swift policy cannot be raised through JSON.",
                    "Native result entry count, per-field/aggregate text, value-list count and final serialized response bytes are bounded. Actual total native counts and truncation flags are retained. Apple's synchronous metadata allocation itself precedes caller projection limits.",
                    "The concurrent service checks cancellation before/after native calls and during projection. An individual synchronous Apple query cannot be interrupted mid-call.",
                    "Global catalog composition remains with the original owner. Host/Tool bindings, App/runtime exposure and physical-device acceptance are separate; these descriptors alone do not make a tool globally callable."
                ], examples: [.init(consumer: "swift", language: "swift", code: example,
                    verification: "sourceReviewed; exactExampleNOT_RUN; nativeAcceptanceRecordedSeparately")])
            entry.frameworks = ["VideoToolbox", "CoreMedia", "CoreFoundation"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.exposure = ["swift": "exposed", "sdk": "notExposed", "agent": "notExposed", "agentFreeCode": "notExposed",
                "expo": "notExposed", "nativescript": "notExposed", "builtinTool": "notExposed"]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/videotoolbox/vtcopyvideoencoderlist(_:_:)",
                "https://developer.apple.com/documentation/videotoolbox/vtcopysupportedpropertydictionaryforencoder(width:height:codectype:encoderspecification:encoderidout:supportedpropertiesout:)",
                "https://developer.apple.com/documentation/videotoolbox/vtishardwaredecodesupported(_:)"
            ]
            entry.errorSemantics = [
                "Native nonzero OSStatus is preserved in NSOSStatusErrorDomain with its exact signed code. It does not become an empty successful list, a fallback encoder or a software-support conclusion.",
                "Unsupported platform, cancellation and violated request/projection limits remain errors. No partial bounded result is returned when projection limits fail.",
                "Sorted property output uses actual native keys; limiting output explicitly reports truncation and the actual original dictionary count. No pagination or completeness beyond that native snapshot is promised."
            ]
            entry.presentation = ["activity": "native video capability query",
                "result": "actual encoder IDs, size-qualified property metadata and exact hardware support observations",
                "composer": "operation-specific explicit codec, size, encoder selector and result limit",
                "open": "notApplicable"]
            return entry
        }
    }
}
