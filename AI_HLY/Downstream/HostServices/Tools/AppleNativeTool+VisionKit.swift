import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var visionKitToolDescription: String {
        "Inspect actual VisionKit document-camera and live-scanner capabilities, or prepare native document/text/barcode options for the original scanner screen. Scan operations return an explicit open-screen action and do not start a camera, request permission or capture anything. The user reviews the request, opens the original native scanner and starts live recognition explicitly. Choose native output, image format/JPEG quality, data types, recognition languages, barcode symbologies, text filter, recognition quality and optional scanner controls. Omitted settings preserve native defaults. There are no input attachments, paths, URLs, serialized presenters or grants. Completed document files are published only by the original visible NativeApp through its scoped FileService; native results and acknowledged saves must never be automatically repeated."
    }

    static var visionKitComposer: HanlinComposerConfiguration {
        .init(panels: [
            .init(id: "visionkit-document-options", title: RuntimeL10n.appleNative("visionKitNative.documentMode"), fields: [
                .init(key: "output", title: RuntimeL10n.appleNative("visionKitNative.documentOutput"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message"))
                    ] + HanlinAppleVisionKitDocumentOutput.allCases.map {
                        .init(id: $0.rawValue, title: RuntimeL10n.appleNative("visionKitNative.output." + $0.rawValue))
                    }),
                .init(key: "imageFormat", title: RuntimeL10n.appleNative("visionKitNative.imageFormat"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "jpeg", title: "JPEG"), .init(id: "png", title: "PNG")
                    ]),
                .init(key: "imageCompressionQuality", title: RuntimeL10n.appleNative("visionKitTool.jpegQuality"),
                    kind: .number, minimum: 0, maximum: 1)
            ]),
            .init(id: "visionkit-live-options", title: RuntimeL10n.appleNative("visionKitNative.dataMode"), fields: [
                .init(key: "dataTypes", title: RuntimeL10n.appleNative("visionKitNative.dataTypes"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "both", title: RuntimeL10n.appleNative("visionKitTool.textAndBarcodes")),
                        .init(id: "text", title: RuntimeL10n.appleNative("visionKitNative.dataType.text")),
                        .init(id: "barcode", title: RuntimeL10n.appleNative("visionKitNative.dataType.barcode"))
                    ]),
                .init(key: "textLanguagesMode", title: RuntimeL10n.appleNative("visionKitNative.languages"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "replace", title: RuntimeL10n.appleNative("visionKitTool.chooseList"))
                    ]),
                .init(key: "textLanguages", title: RuntimeL10n.appleNative("visionKitTool.languagesCommaSeparated"), kind: .text),
                .init(key: "barcodeSymbologiesMode", title: RuntimeL10n.appleNative("visionKitTool.barcodeSymbologies"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "replace", title: RuntimeL10n.appleNative("visionKitTool.chooseList"))
                    ]),
                .init(key: "barcodeSymbologies", title: RuntimeL10n.appleNative("visionKitTool.barcodesCommaSeparated"), kind: .text),
                .init(key: "textContentType", title: RuntimeL10n.appleNative("visionKitTool.textContentType"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults"))
                    ] + HanlinAppleVisionKitTextContentType.allCases.map {
                        .init(id: $0.rawValue, title: RuntimeL10n.appleNative("visionKitTool.textContentType." + $0.rawValue))
                    }),
                .init(key: "qualityLevel", title: RuntimeL10n.appleNative("visionKitNative.quality"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message"))
                    ] + HanlinAppleVisionKitQuality.allCases.map {
                        .init(id: $0.rawValue, title: RuntimeL10n.appleNative("visionKitNative.quality." + $0.rawValue))
                    }),
                .init(key: "recognizesMultipleItems", title: RuntimeL10n.appleNative("visionKitTool.multipleItems"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "isHighFrameRateTrackingEnabled", title: RuntimeL10n.appleNative("visionKitTool.highFrameRate"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "isPinchToZoomEnabled", title: RuntimeL10n.appleNative("visionKitTool.pinchToZoom"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "isGuidanceEnabled", title: RuntimeL10n.appleNative("visionKitTool.guidance"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "isHighlightingEnabled", title: RuntimeL10n.appleNative("visionKitTool.highlighting"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ])
            ])
        ])
    }

    static func visionKitRequest(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> HanlinAppleVisionKitHostRequest {
        try HanlinAppleVisionKitHostRequest.decode(operationID: operationID,
            parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                .canonicalJSONData(limits: .unbounded), as: UTF8.self), inputCount: 0)
    }

    static func applyVisionKitComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard ["visionkit.capabilities", "visionkit.scan_document", "visionkit.scan_data"].contains(operationID) else {
            throw HanlinHostServiceError.invalidRequest("Select an original VisionKit operation.")
        }
        if operationID == "visionkit.capabilities" { return }
        guard visionKitComposer.validationIssues(for: .object(configuration)).isEmpty else {
            throw HanlinHostServiceError.invalidRequest("Select valid native scanner settings.")
        }
        var candidate = parameters
        let stringOptions = operationID == "visionkit.scan_document"
            ? ["output", "imageFormat"] : ["qualityLevel", "textContentType"]
        for key in stringOptions {
            if let value = configuration[key], value != .null, value != .string("model") {
                candidate[key] = key == "textContentType" && value == .string("native") ? nil : value
            }
        }
        if operationID == "visionkit.scan_document" {
            if let value = configuration["imageCompressionQuality"], value != .null {
                candidate["imageCompressionQuality"] = value
            }
        } else {
            if case let .string(value)? = configuration["dataTypes"], value != "model" {
                candidate["dataTypes"] = .array((value == "both" ? ["text", "barcode"] : [value]).map { .string($0) })
            }
            for key in ["textLanguages", "barcodeSymbologies"] {
                switch configuration[key + "Mode"] ?? .string("model") {
                case .string("model"): break
                case .string("native"):
                    // The original configuration UI removes optional empty text.
                    // An explicit mode is therefore needed to clear a model's
                    // list and restore the original absent/native default.
                    candidate[key] = nil
                case .string("replace"):
                    guard case let .string(value)? = configuration[key],
                          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw HanlinHostServiceError.invalidRequest("Supply native names for the selected scanner list.")
                    }
                    let values = value.split(separator: ",", omittingEmptySubsequences: false)
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    candidate[key] = .array(values.map { .string($0) })
                default: throw HanlinHostServiceError.invalidRequest("Select a native scanner list mode.")
                }
            }
            for key in ["recognizesMultipleItems", "isHighFrameRateTrackingEnabled",
                        "isPinchToZoomEnabled", "isGuidanceEnabled", "isHighlightingEnabled"] {
                if let value = configuration[key], value != .null, value != .string("model") {
                    guard value == .string("on") || value == .string("off") else {
                        throw HanlinHostServiceError.invalidRequest("Select a native scanner control setting.")
                    }
                    candidate[key] = .bool(value == .string("on"))
                }
            }
        }
        // Preserve the original request on invalid combinations. The same
        // decoder enforces all native fields and the original trusted budget.
        _ = try visionKitRequest(operationID: operationID, parameters: candidate)
        parameters = candidate
    }

    static func visionKitSessionRequired(_ request: HanlinAppleVisionKitHostRequest) throws -> NativeToolResult {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
        let native: HanlinAppleVisionKitRoute.Request
        switch request {
        case .capabilities: throw HanlinHostServiceError.invalidRequest("A capability read has no scanner continuation.")
        case .document(let value): try value.validate(); native = .document(value)
        case .data(let value): try value.validate(); native = .data(value)
        }
        let route = try HanlinAppleVisionKitRoute.route(request: native)
        let message = RuntimeL10n.appleNative("visionKitTool.continuation")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"), "operationID": .string(request.operationID),
            "operationExecuted": .bool(false), "cameraStarted": .bool(false),
            "continuationScope": .string("nativeApplicationSession"),
            "automaticRetryAllowed": .bool(false), "message": .string(message)
        ])
        return NativeToolResult(
            modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("visionKitNative.title"),
                body: message, systemImage: "doc.viewfinder",
                actions: [.init(type: .openAppRoute, title: RuntimeL10n.appleNative("visionKitTool.openScreen"),
                    systemImage: "doc.viewfinder", route: route)], allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "allowed",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
        #else
        throw HanlinHostServiceError.invalidCallerContext("Native VisionKit scanning is unavailable on this platform.")
        #endif
    }

    static func visionKitResultBlocks(json: String) throws -> [NativeUIBlock] {
        let value = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleVisionKitCapabilities.self, from: Data(json.utf8))
        guard value.operation == .capabilities else {
            throw HanlinHostServiceError.invalidRequest("The scanner tool expected a passive native capability result.")
        }
        func row(_ id: String, _ titleKey: String, _ available: Bool) -> NativeUIKeyValue {
            .init(id: id, key: RuntimeL10n.appleNative(titleKey),
                value: RuntimeL10n.appleNative(available ? "visionKitNative.available" : "visionKitNative.unavailable"))
        }
        return [.init(type: .card, title: RuntimeL10n.appleNative("visionKitNative.availability"),
            body: RuntimeL10n.appleNative("visionKitNative.explicitStartHint"), systemImage: "doc.viewfinder",
            keyValues: [
                row("document-camera", "visionKitNative.documentMode", value.documentCameraSupported),
                row("data-scanner-supported", "visionKitTool.liveSupported", value.dataScannerSupported),
                row("data-scanner-available", "visionKitNative.dataMode", value.dataScannerAvailable),
                .init(id: "camera-authorization", key: RuntimeL10n.appleNative("visionKitNative.cameraPermission"),
                    value: RuntimeL10n.appleNative("visionKitNative.authorization." + value.cameraAuthorization.rawValue)),
                .init(id: "text-languages", key: RuntimeL10n.appleNative("visionKitNative.languages"),
                    value: value.supportedTextRecognitionLanguages.joined(separator: ", ")),
                .init(id: "barcode-symbologies", key: RuntimeL10n.appleNative("visionKitTool.barcodeSymbologies"),
                    value: value.supportedBarcodeSymbologies.joined(separator: ", "))
            ], allowsExpansion: true)]
    }
}
