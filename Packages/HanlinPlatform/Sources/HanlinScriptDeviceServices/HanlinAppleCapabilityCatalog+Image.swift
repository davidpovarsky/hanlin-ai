import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Family contracts are kept beside the native implementation. The host
    /// registers this family in the existing broker and capability catalog.
    static var imageDescriptors: [HanlinAppleCapabilityDescriptor] {
        let definitions = imageDefinitions
        let strings: [String: Any] = ["type": "array", "items": string]
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let properties: [String: Any] = [
            "imageBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64",
                "description": "Encoded image bytes. Supply exactly this field or one host-authorized ResourceInput; never an unapproved URL."],
            "imageIndex": ["type": "integer", "minimum": 0,
                "description": "Zero-based native ImageIO frame index. Required for rendering a multiframe source."],
            "orientation": ["type": "integer", "minimum": 1, "maximum": 8,
                "description": "Explicit EXIF orientation override; otherwise native source orientation is applied."],
            "edits": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleImageEdit"]],
            "encoding": ["$ref": "#/$defs/HanlinAppleImageEncoding"],
            "metadata": ["$ref": "#/$defs/HanlinAppleImageMetadataChanges"],
            "maximumPixelCount": ["type": "integer", "minimum": 1,
                "description": "Optional caller-selected pixel budget checked before decoding and after each edit."],
            "message": nonempty,
            "correctionLevel": ["type": "string", "enum": HanlinImageQRCorrectionLevel.allCases.map(\.rawValue), "default": "M"],
            "moduleScale": ["type": "integer", "minimum": 1, "default": 8],
            "quietZoneModules": ["type": "integer", "minimum": 4, "default": 4]
        ]
        let specs: [(HanlinImageOperation, String, String)] = [
            (.capabilities, "Inspect installed native image encoders, filters and fonts", "בדיקת מקודדים, מסננים וגופנים מקוריים מותקנים"),
            (.metadata, "Read exact ImageIO metadata and frame geometry", "קריאת מטא־דאטה מדויקת וממדי תמונה מקוריים"),
            (.render, "Edit and encode an image with native Core Image and ImageIO", "עריכה וקידוד תמונה באמצעות Core Image ו־ImageIO"),
            (.generateQR, "Generate a native QR image with an explicit quiet zone", "יצירת תמונת QR מקורית עם שוליים תקינים")
        ]
        return specs.map { operation, english, hebrew in
            let operationSchema: [String: Any] = ["type": "string", "const": operation.rawValue]
            var requestProperties = properties.filter { operation.requestKeys.contains($0.key) }
            requestProperties["operation"] = operationSchema
            var request = object(requestProperties, required: ["operation"] + (operation == .generateQR ? ["message"] : []))
            request["$defs"] = reachableDefinitions(in: request, definitions: definitions)
            var responseProperties: [String: Any] = ["operation": operationSchema, "warnings": strings]
            var required = ["operation", "warnings"]
            switch operation {
            case .capabilities:
                responseProperties["capabilities"] = ["$ref": "#/$defs/HanlinAppleImageCapabilities"]
                required.append("capabilities")
            case .metadata:
                responseProperties["input"] = ["$ref": "#/$defs/HanlinAppleImageInfo"]
                required.append("input")
            case .render, .generateQR:
                responseProperties["output"] = ["$ref": "#/$defs/HanlinAppleImageArtifact"]
                responseProperties["outputMetadata"] = ["$ref": "#/$defs/HanlinAppleImageInfo"]
                required += ["output", "outputMetadata"]
                if operation == .render {
                    responseProperties["input"] = ["$ref": "#/$defs/HanlinAppleImageInfo"]
                    required.append("input")
                }
            }
            var response = object(responseProperties, required: required)
            response["$defs"] = reachableDefinitions(in: response, definitions: definitions)
            var record = descriptor(operationID: "image." + operation.rawValue, family: "image", framework: "CoreImage",
                english: english, hebrew: hebrew, request: request, response: response,
                swiftSymbol: "HanlinAppleImageService.execute(_: HanlinImageOperationRequest, input: HanlinAppleResourceInput?, overlayInputs: [HanlinAppleResourceInput], outputURL: URL?) async throws -> HanlinImageOperationResult",
                sourceFile: "HanlinAppleImageService.swift",
                sideEffect: operation == .render || operation == .generateQR ? "transform" : "read",
                limitations: [
                    "The host resolves ResourceInput and output grants before invocation. Base64 and one authorized input are mutually exclusive; remote URLs are rejected.",
                    "Coordinates are pixels with a top-left origin in the orientation-corrected image after preceding edits. Perspective points are convex, clockwise top-left, top-right, bottom-right, bottom-left. Drawing and background colors are unpremultiplied sRGB components.",
                    "Multiframe rendering requires an explicit frame index. Overlays must be single-frame images; every authorized overlay input must be referenced.",
                    "The native renderer produces RGBA8 pixels. It retains an RGB source color space by default and reports conversion to sRGB when the source is not RGB; callers can choose sRGB or Display P3.",
                    "Output is a new encoded artifact. A supplied output file must not exist; cancellation before the exclusive commit publishes no file, and success after commit acknowledges that write.",
                    "PNG is the default. Installed ImageIO destination types are discovered at runtime; quality is accepted for JPEG or HEIC only. JPEG requires an explicit opaque background.",
                    "Metadata uses the original HanlinValue Codable wire format, including exact integer and binary64 values. Source metadata is preserved unless explicitly disabled; location removal strips GPS and IPTC dictionaries.",
                    "Core Text uses an available PostScript font and rejects text that does not fit its rectangle. No arbitrary native filter name or hidden image downscaling is accepted."
                ])
            record.frameworks = ["CoreImage", "ImageIO", "CoreGraphics", "CoreText"]
            record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            record.documentationURLs = ["https://developer.apple.com/documentation/coreimage",
                "https://developer.apple.com/documentation/imageio", "https://developer.apple.com/documentation/coretext"]
            return record
        }
    }

    static var imageDefinitions: [String: Any] {
        let positiveInteger: [String: Any] = ["type": "integer", "minimum": 1]
        let nonnegative: [String: Any] = ["type": "number", "minimum": 0]
        let positive: [String: Any] = ["type": "number", "exclusiveMinimum": 0]
        let unit: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let strings: [String: Any] = ["type": "array", "items": string]
        let color = object(["red": unit, "green": unit, "blue": unit, "alpha": unit], required: ["red", "green", "blue", "alpha"])
        let point = object(["x": nonnegative, "y": nonnegative], required: ["x", "y"])
        let rect = object(["x": nonnegative, "y": nonnegative, "width": positive, "height": positive], required: ["x", "y", "width", "height"])
        let rectRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleImageRect"]
        let colorRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleImageColor"]
        let pointRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleImagePoint"]
        let editProperties: [String: Any] = [
            "rect": rectRef, "width": positiveInteger, "height": positiveInteger,
            "resizeMode": ["type": "string", "enum": HanlinImageResizeMode.allCases.map(\.rawValue), "default": "fit"],
            "degrees": number, "horizontal": boolean, "vertical": boolean,
            "radius": nonnegative, "intensity": unit, "saturation": nonnegative, "brightness": number, "contrast": nonnegative,
            "points": ["type": "array", "items": pointRef], "overlayImageBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
            "overlayInputIndex": ["type": "integer", "minimum": 0], "opacity": unit,
            "text": nonempty, "fontName": nonempty, "fontSize": positive,
            "color": colorRef, "lineWidth": positive, "fill": boolean
        ]
        let edits: [[String: Any]] = HanlinImageEditKind.allCases.map { kind in
            var properties = editProperties.filter { kind.keys.contains($0.key) }
            properties["kind"] = ["type": "string", "const": kind.rawValue]
            let required: [String]
            switch kind {
            case .crop, .drawRectangle: required = ["rect"]
            case .resize: required = ["width", "height"]
            case .rotate: required = ["degrees"]
            case .blur: required = ["radius"]
            case .sepia: required = ["intensity"]
            case .perspective, .drawLine:
                required = ["points"]
                let count = kind == .perspective ? 4 : 2
                properties["points"] = ["type": "array", "items": pointRef, "minItems": count, "maxItems": count]
            case .composite: required = ["rect"]
            case .text: required = ["rect", "text"]
            case .flip, .colorControls: required = []
            }
            var schema = object(properties, required: ["kind"] + required)
            if kind == .composite {
                schema["oneOf"] = [["required": ["overlayImageBase64"], "not": ["required": ["overlayInputIndex"]]],
                                   ["required": ["overlayInputIndex"], "not": ["required": ["overlayImageBase64"]]]]
            }
            if kind == .flip {
                schema["anyOf"] = [["required": ["horizontal"], "properties": ["horizontal": ["const": true]]],
                                   ["required": ["vertical"], "properties": ["vertical": ["const": true]]]]
            }
            if kind == .colorControls { schema["anyOf"] = ["saturation", "brightness", "contrast"].map { ["required": [$0]] } }
            return schema
        }
        let valueRef: [String: Any] = ["$ref": "#/$defs/HanlinValue"]
        func tagged(_ type: String, _ value: [String: Any]? = nil) -> [String: Any] {
            var properties: [String: Any] = ["type": ["type": "string", "const": type]]
            if let value { properties["value"] = value }
            return object(properties, required: value == nil ? ["type"] : ["type", "value"])
        }
        var artifact = object([
            "typeIdentifier": string, "mimeType": string,
            "pixelWidth": positiveInteger, "pixelHeight": positiveInteger,
            "byteCount": positiveInteger, "dataBase64": ["type": "string", "contentEncoding": "base64"],
            "fileURL": ["type": "string", "format": "uri"], "colorSpaceName": string
        ], required: ["typeIdentifier", "pixelWidth", "pixelHeight", "byteCount"])
        artifact["oneOf"] = [["required": ["dataBase64"], "not": ["required": ["fileURL"]]],
                             ["required": ["fileURL"], "not": ["required": ["dataBase64"]]]]
        return [
            "HanlinAppleImageRect": rect, "HanlinAppleImagePoint": point, "HanlinAppleImageColor": color,
            "HanlinAppleImageEdit": ["oneOf": edits],
            "HanlinAppleImageEncoding": object([
                "typeIdentifier": nonempty, "compressionQuality": unit,
                "colorSpace": ["type": "string", "enum": HanlinImageColorSpace.allCases.map(\.rawValue), "default": "source"],
                "backgroundColor": ["allOf": [colorRef, ["properties": ["alpha": ["const": 1]]]]]
            ]),
            "HanlinAppleImageMetadataChanges": object([
                "preserveSource": boolean, "removeLocation": boolean, "imageDescription": string,
                "artist": string, "copyright": string, "dateTimeOriginal": string, "userComment": string, "dpi": positive
            ]),
            "HanlinAppleImageCapabilities": object([
                "readableTypeIdentifiers": strings, "writableTypeIdentifiers": strings,
                "edits": ["type": "array", "items": ["type": "string", "enum": HanlinImageEditKind.allCases.map(\.rawValue)]],
                "nativeFilters": strings, "availablePostScriptFonts": strings, "coordinateSystem": string
            ], required: ["readableTypeIdentifiers", "writableTypeIdentifiers", "edits", "nativeFilters", "availablePostScriptFonts", "coordinateSystem"]),
            "HanlinAppleImageInfo": object([
                "typeIdentifier": string, "imageCount": positiveInteger, "imageIndex": ["type": "integer", "minimum": 0],
                "pixelWidth": positiveInteger, "pixelHeight": positiveInteger,
                "orientation": ["type": "integer", "minimum": 1, "maximum": 8], "hasAlpha": boolean, "properties": valueRef
            ], required: ["typeIdentifier", "imageCount", "imageIndex", "pixelWidth", "pixelHeight", "orientation", "hasAlpha", "properties"]),
            "HanlinAppleImageArtifact": artifact,
            // This describes HanlinPlatformContracts.HanlinValue's existing
            // Codable representation; it does not introduce another value DTO.
            "HanlinValue": ["oneOf": [
                tagged("null"), tagged("bool", boolean), tagged("string", string),
                tagged("integer", ["type": "string", "pattern": "^-?(0|[1-9][0-9]*)$"]),
                tagged("number", ["type": "string", "pattern": "^[0-9a-f]{16}$"]),
                tagged("data", object(["base64url": string, "byteCount": ["type": "integer", "minimum": 0]], required: ["base64url", "byteCount"])),
                tagged("array", ["type": "array", "items": valueRef]),
                tagged("object", ["type": "array", "items": object(["key": string, "value": valueRef], required: ["key", "value"])])
            ]]
        ]
    }
}
