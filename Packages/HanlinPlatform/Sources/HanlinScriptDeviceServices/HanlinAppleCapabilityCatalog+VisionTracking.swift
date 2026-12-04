import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Root catalog/Host registration consumes this same typed operation.
    public static var visionTrackingDescriptors: [HanlinAppleCapabilityDescriptor] {
        let unit: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        let nonnegativeInteger: [String: Any] = ["type": "integer", "minimum": 0]
        let positiveInteger: [String: Any] = ["type": "integer", "minimum": 1]
        let bounds = object(["x": unit, "y": unit,
                             "width": ["type": "number", "exclusiveMinimum": 0, "maximum": 1],
                             "height": ["type": "number", "exclusiveMinimum": 0, "maximum": 1]],
                            required: ["x", "y", "width", "height"])
        let request = object([
            "operation": ["type": "string", "const": "track_object"],
            "inputsBase64": ["type": "array", "minItems": 1,
                              "items": ["type": "string", "minLength": 4, "contentEncoding": "base64"],
                              "description": "An ordered sequence of single-image encodings. Swift callers may instead supply authorized ResourceInput values. The trusted host enforces its frame/byte/pixel budget."],
            "orientations": ["type": "array", "minItems": 1,
                              "items": ["type": ["integer", "null"], "minimum": 1, "maximum": 8],
                              "description": "Exactly one entry per frame. An integer overrides EXIF orientation; a null entry retains that frame's metadata."],
            "initialBounds": bounds,
            "revision": ["type": "integer", "const": 2],
            "minimumConfidence": ["type": "number", "minimum": 0, "maximum": 1, "default": 0,
                                   "description": "Classifies an actual observation as lost below this threshold. The observation is retained unchanged. Native confidence zero is always lost."]
        ], required: ["operation", "inputsBase64", "initialBounds"])
        let rectRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionRect"]
        let imageRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionImageInfo"]
        let observationRef: [String: Any] = ["$ref": "#/$defs/HanlinAppleVisionTrackingObservation"]
        let definitions: [String: Any] = [
            "HanlinAppleVisionRect": object(["x": number, "y": number, "width": number, "height": number],
                                           required: ["x", "y", "width", "height"]),
            "HanlinAppleVisionImageInfo": object([
                "pixelWidth": integer, "pixelHeight": integer, "orientation": integer,
                "originalPixelWidth": integer, "originalPixelHeight": integer, "wasDownsampled": boolean
            ], required: ["pixelWidth", "pixelHeight", "orientation", "originalPixelWidth", "originalPixelHeight", "wasDownsampled"]),
            // Exact serialized subset of the original HanlinAppleVisionObservation.
            "HanlinAppleVisionTrackingObservation": object([
                "id": ["type": "string", "format": "uuid"], "kind": ["type": "string", "const": "trackedObject"],
                "confidence": unit, "bounds": rectRef
            ], required: ["id", "kind", "confidence", "bounds"]),
            "HanlinAppleVisionTrackingFrame": ["oneOf": [
                object(["index": nonnegativeInteger, "status": ["type": "string", "enum": ["tracked", "lost"]],
                        "image": imageRef, "observation": observationRef],
                       required: ["index", "status", "image", "observation"]),
                object(["index": nonnegativeInteger, "status": ["type": "string", "const": "missing"], "image": imageRef],
                       required: ["index", "status", "image"])
            ]]
        ]
        var response = object([
            "operation": ["type": "string", "const": "track_object"], "requestRevision": ["type": "integer", "const": 2],
            "minimumConfidence": unit, "totalFrames": positiveInteger, "completedFrames": positiveInteger,
            "frames": ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/HanlinAppleVisionTrackingFrame"]],
            "warnings": ["type": "array", "items": string]
        ], required: ["operation", "requestRevision", "minimumConfidence", "totalFrames", "completedFrames", "frames", "warnings"])
        response["$defs"] = definitions
        var record = descriptor(operationID: "vision.track_object", family: "vision", framework: "Vision",
            english: "Track an object through ordered images", hebrew: "מעקב אחר אובייקט ברצף תמונות",
            request: request, response: response,
            swiftSymbol: "HanlinAppleVisionService.trackObject(_:inputs:budget:progress:) async throws -> HanlinAppleVisionTrackingResult",
            sourceFile: "HanlinAppleVisionService+Tracking.swift", limitations: [
                "Uses one current native TrackObjectRequest revision2 per call. Available on iOS/tvOS 18, macOS 15, visionOS 2, watchOS 27 and later; unsupported explicit revisions are rejected.",
                "The complete request, every inline encoding and every external URL shape are validated before opening a resource lease. Authorized file inputs use the original coordinated snapshot; remote URLs are rejected.",
                "Standard trusted policy: at most 120 frames, 16 MiB encoded per frame, 64 MiB encoded total, 4096 pixels per dimension and 16777216 pixels per frame. Trusted Swift/Host code may supply another positive budget; model input cannot raise it.",
                "Before copying a frame, the original coordinated snapshot receives the lesser of its per-frame bound and remaining aggregate byte budget. The opened file descriptor and bounded reads enforce that snapshot limit; one lookahead byte is never written. Pixel metadata is checked before decoding and actual dimensions are checked afterwards.",
                "One encoded image per frame; no implicit frame selection or downscaling. Native ImageIO completion/decodability is not a claim of encoded-file integrity.",
                "Initial bounds and returned bounds use the orientation-corrected full image and a normalized top-left origin. The initial box must fit inside that image. Returned native geometry is not clipped or predicted.",
                "Missing means Vision returned no observation. Lost means native confidence is zero or below the explicit threshold. Low-confidence observations retain their real native UUID, confidence and box; no identity recognition is performed.",
                "The tracker and input snapshots are call-local. Cancellation joins/cancels the native task, cleans the current snapshot, and returns no completed result. Progress reports only actually completed frames.",
                "No camera capture, persistent session, write, output artifact or external-app action is implied. Global catalog, generated consumer routes and original Host registration are separate integration gates."
            ])
        record.minimumIOSVersion = "18.0"
        record.frameworks = ["Vision", "ImageIO", "CoreGraphics"]
        record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
        record.documentationURLs = ["https://developer.apple.com/documentation/vision/trackobjectrequest",
                                    "https://developer.apple.com/documentation/vision/statefulrequest"]
        record.exposure["sdk"] = "notExposed"
        record.presentation = ["result": "Ordered native observation frames with actual confidence and normalized bounds",
                               "composer": "Explicit initial bounds, ordered inputs, orientation overrides and confidence threshold",
                               "appleOpen": "notApplicable"]
        record.errorSemantics = ["Invalid structure, source ambiguity, unsupported revision and policy admission failures are explicit errors.",
                                 "Native decoding or tracking errors are propagated; missing/lost observations are typed frame outcomes.",
                                 "Cancellation produces no success result or write receipt."]
        return [record]
    }
}
