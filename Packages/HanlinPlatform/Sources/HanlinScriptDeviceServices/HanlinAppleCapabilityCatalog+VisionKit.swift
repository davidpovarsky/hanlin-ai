import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Pure family metadata. The original Host owns registration and explicit, trusted UI continuation.
    public static var visionKitDescriptors: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let positive: [String: Any] = ["type": "integer", "minimum": 1]
        let nonnegative: [String: Any] = ["type": "integer", "minimum": 0]
        let unit: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        func ref(_ name: String) -> [String: Any] { ["$ref": "#/$defs/" + name] }
        let point = object(["x": number, "y": number], required: ["x", "y"])
        let quad = object(["topLeft": ref("HanlinAppleVisionKitPoint"), "topRight": ref("HanlinAppleVisionKitPoint"),
                           "bottomRight": ref("HanlinAppleVisionKitPoint"), "bottomLeft": ref("HanlinAppleVisionKitPoint")],
                          required: ["topLeft", "topRight", "bottomRight", "bottomLeft"])
        let viewport = object(["x": number, "y": number,
                               "width": ["type": "number", "exclusiveMinimum": 0],
                               "height": ["type": "number", "exclusiveMinimum": 0]], required: ["x", "y", "width", "height"])
        let common: [String: Any] = ["id": ["type": "string", "format": "uuid"],
                                     "bounds": ref("HanlinAppleVisionKitQuadrilateral"), "confidence": unit]
        var textItem = common
        textItem["kind"] = ["type": "string", "const": "text"]
        textItem["transcript"] = string
        var barcodeItem = common
        barcodeItem["kind"] = ["type": "string", "const": "barcode"]
        barcodeItem["payloadStringValue"] = string
        barcodeItem["symbology"] = string
        let item: [String: Any] = ["oneOf": [
            object(textItem, required: ["id", "kind", "bounds", "confidence", "transcript"]),
            object(barcodeItem, required: ["id", "kind", "bounds", "confidence", "symbology"])
        ]]
        let image = object(["typeIdentifier": string, "mimeType": string, "pixelWidth": positive,
                            "pixelHeight": positive, "byteCount": positive,
                            "dataBase64": ["type": "string", "contentEncoding": "base64"], "colorSpaceName": string],
                           required: ["typeIdentifier", "pixelWidth", "pixelHeight", "byteCount", "dataBase64"])
        let pdf = object(["fileName": string, "mimeType": ["type": "string", "const": "application/pdf"],
                          "dataBase64": ["type": "string", "contentEncoding": "base64"], "byteCount": positive,
                          "pageCount": positive, "isEncrypted": boolean, "pixelWidth": positive, "pixelHeight": positive],
                         required: ["fileName", "mimeType", "dataBase64", "byteCount", "pageCount"])
        let page = object(["pageNumber": positive, "pixelWidth": positive, "pixelHeight": positive,
                           "image": ref("HanlinAppleVisionKitImageArtifact")], required: ["pageNumber", "pixelWidth", "pixelHeight"])
        let snapshot = object(["sequence": positive, "coordinateSpace": ["type": "string", "const": "scannerViewPoints"],
                               "viewport": ref("HanlinAppleVisionKitViewport"), "nativeItemCount": nonnegative,
                               "omittedItemCount": nonnegative, "isIncomplete": boolean,
                               "limits": ["type": "array", "uniqueItems": true,
                                          "items": ["type": "string", "enum": ["itemCount", "itemPayloadBytes", "totalPayloadBytes"]]],
                               "items": ["type": "array", "items": ref("HanlinAppleVisionKitDataItem")]],
                              required: ["sequence", "coordinateSpace", "viewport", "nativeItemCount", "omittedItemCount", "isIncomplete", "limits", "items"])
        let definitions: [String: Any] = [
            "HanlinAppleVisionKitPoint": point, "HanlinAppleVisionKitQuadrilateral": quad,
            "HanlinAppleVisionKitViewport": viewport, "HanlinAppleVisionKitDataItem": item,
            "HanlinAppleVisionKitDataSnapshot": snapshot, "HanlinAppleVisionKitDocumentPage": page,
            // Exact inline subsets of the existing ImageArtifact/PDFArtifact, without a new DTO or file writer.
            "HanlinAppleVisionKitImageArtifact": image, "HanlinAppleVisionKitPDFArtifact": pdf
        ]
        let capabilities = object([
            "operation": ["type": "string", "const": "capabilities"],
            "documentCameraSupported": boolean, "dataScannerSupported": boolean, "dataScannerAvailable": boolean,
            "cameraAuthorization": ["type": "string", "enum": ["notDetermined", "restricted", "denied", "authorized", "unknown"]],
            "supportedTextRecognitionLanguages": strings, "supportedBarcodeSymbologies": strings,
            "documentCameraHasNativePageLimit": ["type": "boolean", "const": false],
            "requiresExplicitPresentation": ["type": "boolean", "const": true],
            "liveScannerRequiresExplicitStart": ["type": "boolean", "const": true]
        ], required: ["operation", "documentCameraSupported", "dataScannerSupported", "dataScannerAvailable", "cameraAuthorization",
                       "supportedTextRecognitionLanguages", "supportedBarcodeSymbologies", "documentCameraHasNativePageLimit",
                       "requiresExplicitPresentation", "liveScannerRequiresExplicitStart"])
        var documentRequest = object([
            "operation": ["type": "string", "const": "scan_document"],
            "output": ["type": "string", "enum": HanlinAppleVisionKitDocumentOutput.allCases.map(\.rawValue), "default": "images_and_pdf"],
            "imageFormat": ["type": "string", "enum": ["jpeg", "png"], "default": "jpeg"],
            "imageCompressionQuality": ["type": "number", "minimum": 0, "maximum": 1, "default": 0.9]
        ], required: ["operation"])
        documentRequest["allOf"] = [["if": ["required": ["imageFormat"], "properties": ["imageFormat": ["const": "png"]]],
                                     "then": ["not": ["required": ["imageCompressionQuality"]]]]]
        var documentResponse = object([
            "operation": ["type": "string", "const": "scan_document"], "nativePageCount": positive, "nativeTitle": string,
            "pages": ["type": "array", "minItems": 1, "items": ref("HanlinAppleVisionKitDocumentPage")],
            "pdf": ref("HanlinAppleVisionKitPDFArtifact"), "warnings": strings
        ], required: ["operation", "nativePageCount", "nativeTitle", "pages", "warnings"])
        documentResponse["$defs"] = definitions
        let boundedNames: [String: Any] = ["type": "array", "maxItems": 64, "uniqueItems": true,
                                           "items": ["type": "string", "minLength": 1, "maxLength": 128]]
        var dataRequest = object([
            "operation": ["type": "string", "const": "scan_data"],
            "dataTypes": ["type": "array", "minItems": 1, "maxItems": 2, "uniqueItems": true,
                           "items": ["type": "string", "enum": ["text", "barcode"]], "default": ["text", "barcode"]],
            "textLanguages": boundedNames,
            "textContentType": ["type": "string", "enum": HanlinAppleVisionKitTextContentType.allCases.map(\.rawValue)],
            "barcodeSymbologies": boundedNames,
            "qualityLevel": ["type": "string", "enum": HanlinAppleVisionKitQuality.allCases.map(\.rawValue), "default": "balanced"],
            "recognizesMultipleItems": ["type": "boolean", "default": false],
            "isHighFrameRateTrackingEnabled": ["type": "boolean", "default": true],
            "isPinchToZoomEnabled": ["type": "boolean", "default": true],
            "isGuidanceEnabled": ["type": "boolean", "default": true],
            "isHighlightingEnabled": ["type": "boolean", "default": false]
        ], required: ["operation"])
        let enabledTypeConstraints: [[String: Any]] = [
            ["if": ["required": ["dataTypes"], "properties": ["dataTypes": ["not": ["contains": ["const": "text"]]]]],
             "then": ["not": ["anyOf": [["required": ["textLanguages"]], ["required": ["textContentType"]]]]]],
            ["if": ["required": ["dataTypes"], "properties": ["dataTypes": ["not": ["contains": ["const": "barcode"]]]]],
             "then": ["not": ["required": ["barcodeSymbologies"]]]]
        ]
        dataRequest["allOf"] = enabledTypeConstraints
        var dataResponse = object([
            "operation": ["type": "string", "const": "scan_data"], "nativeDidStart": ["type": "boolean", "const": true],
            "nativeSnapshotReceived": boolean, "snapshot": ref("HanlinAppleVisionKitDataSnapshot")
        ], required: ["operation", "nativeDidStart", "nativeSnapshotReceived"])
        dataResponse["oneOf"] = [
            ["properties": ["nativeSnapshotReceived": ["const": false]], "not": ["required": ["snapshot"]]],
            ["properties": ["nativeSnapshotReceived": ["const": true]], "required": ["snapshot"]]
        ]
        dataResponse["$defs"] = definitions
        let contracts: [(HanlinAppleVisionKitOperation, [String: Any], [String: Any], String, String, String)] = [
            (.capabilities, object(["operation": ["type": "string", "const": "capabilities"]], required: ["operation"]),
             capabilities, "Inspect native camera-scanner availability", "בדיקת זמינות סורקי המצלמה המקוריים",
             "HanlinAppleVisionService.visionKitCapabilities() throws -> HanlinAppleVisionKitCapabilities"),
            (.scanDocument, documentRequest, documentResponse, "Scan document pages with Apple's document camera", "סריקת עמודי מסמך במצלמה המקורית",
             "HanlinAppleVisionService.scanDocument(_:presentation:budget:) async throws -> HanlinAppleVisionKitDocumentResult"),
            (.scanData, dataRequest, dataResponse, "Scan live text and barcodes with an explicit start", "סריקת טקסט וברקודים חיה בהפעלה מפורשת",
             "HanlinAppleVisionService.scanData(_:presentation:budget:progress:) async throws -> HanlinAppleVisionKitDataResult")
        ]
        return contracts.map { operation, request, response, english, hebrew, symbol in
            let captures = operation != .capabilities
            var record = descriptor(operationID: "visionkit." + operation.rawValue, family: "visionkit", framework: "VisionKit",
                english: english, hebrew: hebrew, request: request, response: response, swiftSymbol: symbol,
                sourceFile: "HanlinAppleVisionService+VisionKit.swift", sideEffect: captures ? "userInterface" : "read",
                usageDescriptions: captures ? ["NSCameraUsageDescription"] : [], requiresPermission: captures,
                limitations: [
                    "Requires iOS and native hardware support; Mac Catalyst is unavailable. Runtime capability inspection never requests permission or starts capture.",
                    "Only an original, current Host UI action can provide the non-Codable MainActor presenter. Serialized routes, model arguments and headless agent contexts cannot grant presentation authority.",
                    "DataScannerViewController.startScanning is called only by the visible Host's explicit Controls.start. Controls.stop returns the last actual native snapshot; an absent snapshot means no delegate snapshot was received.",
                    "Live results retain native UUIDs, text or barcode values, confidence and quadrilaterals in scanner-view points with the actual viewport. No guessed normalized coordinates or fabricated camera observations.",
                    "Only one latest snapshot is retained. The trusted default admits the first 100 native items, at most 65536 UTF-8 payload bytes per item and 1048576 per snapshot; omitted items and exact limit reasons mark the snapshot incomplete. The progress callback is synchronous and has no internal backlog.",
                    "VisionKit exposes no document-camera maximum-page setting. Default post-capture admission is 20 pages, 8192 pixels per dimension, 24000000 pixels per page, 96000000 pixels total. These bounds do not limit Apple's internal capture allocation.",
                    "Native page encoding is admitted at 16 MiB per page and 64 MiB total before base64/PDF conversion. The existing PDF service encodes the document; its 64 MiB bound is checked afterwards. No independent PDF engine or FileService writes.",
                    "Trusted Swift code may change the positive policy. Model JSON cannot change policy or authorization; its wire byte count is checked before Data/JSON parsing.",
                    "Cancellation before a native completion stops/dismisses once. A native completion that arrived first is retained while bounded conversion and dismissal join; current owner authority is rechecked before delivery.",
                    "Supported barcode names come from the current Vision barcode request; actual DataScanner availability and native errors remain authoritative. Currency text filtering requires iOS 17.",
                    "Global catalog, Host bindings, visible Start/Stop/Cancel integration and physical-device camera interaction require their own acceptance; native compile or fixture tests do not prove those user flows."
                ])
            // The native controllers began at iOS 13/16, but this original product's verified SDK target is iOS 27.
            record.minimumIOSVersion = "27.0"
            record.allowedContexts = captures ? ["mainApplication"] : ["mainApplication", "appIntent"]
            record.requiresForeground = captures
            record.exposure["sdk"] = "notExposed"
            record.frameworks = ["VisionKit", "Vision", "UIKit", "AVFoundation"] + (operation == .scanDocument ? ["ImageIO", "PDFKit"] : [])
            record.documentationURLs = ["https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller",
                                        "https://developer.apple.com/documentation/visionkit/datascannerviewcontroller",
                                        "https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera"]
            record.presentation = ["composer": "Explicit document format/output or live text/barcode/native scanner options",
                                   "result": "Original image/PDF artifacts or latest native items with viewport geometry",
                                   "appleOpen": "Original FileService/QuickLook integration is a Host responsibility"]
            record.errorSemantics = ["Invalid requests and trusted-policy violations are errors before presentation or result handoff.",
                                     "Unsupported hardware, restricted/denied camera authorization and native unavailability are distinct outcomes.",
                                     "Native failures retain their NSError domain and code with bounded text; cancellation before native completion throws CancellationError.",
                                     "Document output is never silently truncated to the page budget. Live item omission is explicit in the snapshot."]
            return record
        }
    }
}
