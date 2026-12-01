import Foundation

extension HanlinAppleCapabilityCatalog {
    static var visionOperations: [HanlinAppleCapabilityDescriptor] {
        let normalized: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        let nonempty: [String: Any] = ["type": "string", "minLength": 1]
        let strings: [String: Any] = ["type": "array", "items": string]
        var definitions: [String: Any] = [
            "HanlinAppleVisionRect": object(["x": number, "y": number, "width": number, "height": number],
                                           required: ["x", "y", "width", "height"]),
            "HanlinAppleVisionPoint": object(["x": number, "y": number, "confidence": number], required: ["x", "y"]),
            "HanlinAppleVisionTextCandidate": object(["text": string, "confidence": number], required: ["text", "confidence"]),
            "HanlinAppleVisionObservation": object([
                "id": ["type": "string", "format": "uuid"], "kind": string, "confidence": number,
                "bounds": ["$ref": "#/$defs/HanlinAppleVisionRect"],
                "corners": ["type": "object", "additionalProperties": ["$ref": "#/$defs/HanlinAppleVisionPoint"]],
                "text": string, "textCandidates": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionTextCandidate"]],
                "identifier": string, "symbology": string, "payloadBase64": string,
                "supplementalText": string, "supplementalPayloadBase64": string,
                "isGS1DataCarrier": boolean, "isColorInverted": boolean,
                "rollRadians": number, "yawRadians": number, "pitchRadians": number,
                "points": ["type": "object", "additionalProperties": ["$ref": "#/$defs/HanlinAppleVisionPoint"]],
                "landmarks": ["type": "object", "additionalProperties": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionPoint"]]],
                "chirality": string, "upperBodyOnly": boolean
            ], required: ["id", "kind", "confidence"]),
            "HanlinAppleVisionImageInfo": object([
                "pixelWidth": integer, "pixelHeight": integer, "orientation": integer,
                "originalPixelWidth": integer, "originalPixelHeight": integer, "wasDownsampled": boolean
            ], required: ["pixelWidth", "pixelHeight", "orientation", "originalPixelWidth", "originalPixelHeight", "wasDownsampled"]),
            "HanlinAppleVisionImageResult": object([
                "kind": string, "mimeType": ["type": "string", "const": "image/png"],
                "pixelWidth": integer, "pixelHeight": integer, "dataBase64": string
            ], required: ["kind", "mimeType", "pixelWidth", "pixelHeight", "dataBase64"]),
            "HanlinAppleVisionFeaturePrint": object([
                "revision": integer, "elementType": string, "elementCount": integer, "dataBase64": string
            ], required: ["revision", "elementType", "elementCount", "dataBase64"])
        ]
        definitions.merge(visionDocumentDefinitions) { original, _ in original }
        var response = object([
            "operation": string, "image": ["$ref": "#/$defs/HanlinAppleVisionImageInfo"],
            "requestRevision": integer, "supportedLanguages": strings, "effectiveLanguages": strings,
            "supportedSymbologies": strings, "text": string,
            "observations": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionObservation"]],
            "totalObservations": integer, "truncated": boolean,
            "outputImages": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionImageResult"]],
            "instanceIDs": ["type": "array", "items": integer],
            "featurePrint": ["$ref": "#/$defs/HanlinAppleVisionFeaturePrint"], "distance": number,
            "documents": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleVisionDocument"]],
            "warnings": strings
        ], required: ["operation", "observations", "outputImages", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "imageBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64",
                            "description": "Encoded image bytes. Native SDK callers may instead supply an authorized Data/fileURL input."],
            "comparisonImageBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
            "orientation": ["type": "integer", "minimum": 1, "maximum": 8,
                            "description": "EXIF orientation override; otherwise ImageIO metadata is respected."],
            "comparisonOrientation": ["type": "integer", "minimum": 1, "maximum": 8],
            "maximumImageDimension": ["type": "integer", "minimum": 1,
                                      "description": "Optional caller-controlled ImageIO downsampling; omitted retains native image resolution."],
            "region": object(["x": normalized, "y": normalized, "width": ["type": "number", "exclusiveMinimum": 0, "maximum": 1], "height": ["type": "number", "exclusiveMinimum": 0, "maximum": 1]],
                              required: ["x", "y", "width", "height"]),
            "revision": ["type": "integer", "minimum": 1,
                         "description": "An explicit revision is exact and must belong to the native request's supportedRevisions. For unpinned barcode requests only, an empty/failed model is retried with earlier supported revisions that retain every explicitly requested symbology. requestRevision and warnings report the native algorithm used."],
            "recognitionLevel": ["type": "string", "enum": HanlinAppleVisionRecognitionLevel.allCases.map(\.rawValue), "default": "accurate"],
            "recognitionLanguages": ["type": "array", "minItems": 1, "uniqueItems": true, "items": nonempty],
            "automaticallyDetectsLanguage": boolean, "usesLanguageCorrection": boolean,
            "customWords": ["type": "array", "items": nonempty],
            "minimumTextHeight": normalized,
            "topCandidates": ["type": "integer", "minimum": 1, "maximum": 10, "default": 1,
                              "description": "Vision's documented native maximum is ten candidates per text observation."],
            "symbologies": ["type": "array", "minItems": 1, "uniqueItems": true, "items": nonempty],
            "coalesceCompositeSymbologies": boolean, "minimumConfidence": normalized,
            "limit": ["type": "integer", "minimum": 1, "description": "Caller output limit; totalObservations and truncated remain explicit."],
            "minimumAspectRatio": normalized, "maximumAspectRatio": normalized,
            "quadratureTolerance": ["type": "number", "minimum": 0, "maximum": 45],
            "minimumSize": normalized,
            "maximumObservations": ["type": "integer", "minimum": 0, "default": 0,
                                    "description": "Native rectangle setting; zero requests all detections."],
            "maximumHandCount": ["type": "integer", "minimum": 1,
                                 "description": "Revision1 has a real native maximum of six hands; the request rejects larger values for that revision."],
            "upperBodyOnly": boolean, "includeOutputImage": ["type": "boolean", "default": false],
            "instanceIDs": ["type": "array", "uniqueItems": true, "items": ["type": "integer", "minimum": 1],
                            "description": "Detected foreground instance IDs. Omit or pass [] to select all foreground instances."],
            "cropToInstances": ["type": "boolean", "default": false],
            "quality": ["type": "string", "enum": HanlinAppleVisionQuality.allCases.map(\.rawValue), "default": "accurate"],
            "cropAndScale": ["type": "string", "enum": HanlinAppleVisionCropAndScale.allCases.map(\.rawValue), "default": "scaleFill"]
        ]
        let specs: [(HanlinVisionOperation, String, String)] = [
            (.supportedLanguages, "Discover native OCR languages for the selected level/revision", "גילוי שפות OCR הזמינות במערכת"),
            (.recognizeText, "Recognize text with language, confidence and geometry", "זיהוי טקסט עם שפה, ביטחון ומיקום"),
            (.documentCapabilities, "Discover native document languages and Swift Vision barcode identifiers", "גילוי שפות וסוגי ברקודים לניתוח מסמכים"),
            (.recognizeDocument, "Read native document structure, tables, cells, paragraphs and lists", "קריאת מבנה מסמך, טבלאות, תאים, פסקאות ורשימות"),
            (.supportedSymbologies, "Discover native barcode symbologies", "גילוי סוגי ברקודים נתמכים"),
            (.barcodes, "Detect and decode barcodes and QR payloads", "זיהוי ופענוח ברקודים וקודי QR"),
            (.rectangles, "Detect document and object rectangles", "זיהוי מלבני מסמכים ועצמים"),
            (.classifyImage, "Classify image content using Apple's native model", "סיווג תוכן תמונה במודל המקורי"),
            (.faces, "Detect face geometry without identifying people", "זיהוי מיקום פנים ללא זיהוי זהות"),
            (.faceLandmarks, "Detect native facial landmarks and angles", "זיהוי נקודות ציון וזוויות פנים"),
            (.humanRectangles, "Detect human body regions", "זיהוי אזורי גוף בתמונה"),
            (.bodyPose, "Detect human body joints and confidence", "זיהוי תנוחת גוף ומפרקים"),
            (.handPose, "Detect hand joints and chirality", "זיהוי מפרקי יד ויד ימין או שמאל"),
            (.attentionSaliency, "Detect regions likely to attract visual attention", "זיהוי אזורים מושכי תשומת לב"),
            (.objectSaliency, "Detect salient object regions", "זיהוי אזורי עצמים בולטים"),
            (.foregroundMask, "Create a mask for selected foreground instances", "יצירת מסכת עצמים נבחרים"),
            (.removeBackground, "Render foreground instances on a transparent background", "הסרת רקע ושמירת שקיפות"),
            (.personSegmentation, "Create a native person segmentation mask", "יצירת מסכת הפרדה של אנשים"),
            (.featurePrint, "Generate a versioned native image feature print", "הפקת מאפייני תמונה מקוריים"),
            (.compareImages, "Measure native feature-print distance between images", "השוואת דמיון בין תמונות")
        ]
        return specs.map { operation, english, hebrew in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation.requiresImage { required.append("imageBase64") }
            if operation == .compareImages { required.append("comparisonImageBase64") }
            var record = descriptor(operationID: "vision." + operation.rawValue, family: "vision", framework: "Vision",
                english: english, hebrew: hebrew, request: object(request, required: required), response: response,
                swiftSymbol: "HanlinAppleVisionService.execute(_: HanlinVisionOperationRequest, input: HanlinAppleVisionInput?, comparisonInput: HanlinAppleVisionInput?) async throws -> HanlinVisionOperationResult",
                sourceFile: "HanlinAppleVisionService.swift",
                limitations: [
                    "Image analysis is local. The first image/frame of an ImageIO container is used; video tracking and live-camera scanning are separate native APIs.",
                    "All returned bounds, corners, landmarks and joints use normalized coordinates in the orientation-corrected image with a top-left origin. Native observations outside the image are preserved.",
                    "OCR confidence is the top recognized text candidate's score. Other observation and joint scores remain the native model's estimates.",
                    "Only actual native supported languages, barcode symbologies and request revisions are accepted. A base-language alias resolves to an available identifier; unsupported explicit locales fail.",
                    "No default image-size or result-count ceiling is imposed; callers can choose downsampling and output limits. Large images and model execution remain subject to real device resources.",
                    operation == .recognizeDocument || operation == .documentCapabilities
                        ? "Cancellation cancels the joined native Swift request task and suppresses stale results. A file provider may finish its coordinated read before cancellation is observed."
                        : "Cancellation invokes VNRequest.cancel and suppresses stale results. A file provider may finish its coordinated read before cancellation is observed.",
                    "Input file URLs must already be authorized by the host. Security-scoped access and a coordinated immutable data snapshot are used; no network URL is fetched.",
                    "Face/pose outputs do not identify a person. Classifier labels are native technical identifiers; similarity distance is not an identity or verification decision.",
                    "PNG mask/cutout outputs preserve the source. The host stores/shares them through its existing artifact service; no source-app deep link is fabricated."
                ])
            if operation == .recognizeDocument || operation == .documentCapabilities {
                record.sourcePath = "Packages/HanlinPlatform/Sources/HanlinScriptDeviceServices/HanlinAppleVisionService+Documents.swift"
                record.limitations.append("Document analysis uses the public Swift RecognizeDocumentsRequest on iOS/macOS26 or later. Discover its own language and barcode identifiers with vision.document_capabilities; these are distinct from the Objective-C barcode identifiers. Native table ranges are zero-based and inclusive. Nested content and reading order come directly from Vision; no layout is inferred from OCR boxes.")
                record.limitations.append("Document requests use native async task cancellation; their joined worker suppresses stale results. Confidence/limit filter whole document observations, preserving the complete selected hierarchy. No data-detector match is treated as an instruction or automatically opened.")
            }
            if operation == .barcodes {
                record.limitations.append("Without a caller-selected revision, Vision barcode detection retries earlier installed revisions after an empty/failed native result. Every explicit symbology must be supported by the retry; an explicit revision is never changed. Results and warnings identify the actual native revision, including known model differences on simulators.")
            }
            record.frameworks = ["Vision", "ImageIO", "CoreImage"]
            record.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            record.presentation = [
                "activity": "vision analysis; cancellation",
                "result": operation == .recognizeText ? "text lines with confidence and image overlays" :
                    [.foregroundMask, .removeBackground, .personSegmentation, .attentionSaliency, .objectSaliency].contains(operation) ?
                        "image mask/cutout; bounds overlays" : "native observations; image overlays",
                "composer": "authorized image; operation-specific parameters; region; output limits",
                "open": "Host image/result preview or share/export; no external app URL."
            ]
            record.documentationURLs = [
                "https://developer.apple.com/documentation/vision/original-objective-c-and-swift-api",
                "https://developer.apple.com/documentation/vision/vnrecognizetextrequest",
                "https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest"
            ]
            if operation == .recognizeDocument || operation == .documentCapabilities {
                record.documentationURLs = [
                    "https://developer.apple.com/documentation/vision/recognizedocumentsrequest",
                    "https://developer.apple.com/documentation/vision/documentobservation",
                    "https://developer.apple.com/videos/play/wwdc2025/272/"
                ]
                record.examples.append(.init(consumer: "swift", language: "swift", code:
                    """
                    var request = HanlinVisionOperationRequest(operation: .recognizeDocument)
                    request.recognitionLanguages = ["en-US"]
                    let result = try await HanlinAppleVisionService().execute(request, input: .data(imageData))
                    let tables = result.documents?.first?.content.tables
                    """,
                    verification: "sourceReviewed; nativeExecutionNOT_RUN"))
            }
            if operation == .recognizeText {
                record.examples = [.init(consumer: "swift", language: "swift", code:
                    "var request = HanlinVisionOperationRequest(operation: .recognizeText)\nrequest.recognitionLanguages = [\"he-IL\", \"en-US\"]\nrequest.usesLanguageCorrection = false\nlet result = try await HanlinAppleVisionService().execute(request, input: .data(imageData))",
                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            }
            return record
        }
    }
}
