import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var roomPlanToolDescription: String {
        "Inspect actual native RoomPlan platform, LiDAR hardware and camera authorization, or prepare a room capture in the original VisionKit application. Preparing a capture only returns an open-screen action. The user grants camera access and starts capture explicitly in the current native presentation. Omitted coaching, model and export options preserve native defaults. Select native JSON or USDZ exports and optional mesh or parametric USD mode; all output destinations are issued by the original scoped FileService. Capture completion, geometry projection, native export commit and Host file registration remain separate facts. A late cancellation never erases an acknowledged export and never triggers automatic retry. No input attachments, caller paths, arbitrary URLs, serialized presenters or authority are accepted."
    }

    static var roomPlanComposer: HanlinComposerConfiguration {
        .init(panels: [
            .init(id: "visionkit-room-options", title: RuntimeL10n.appleNative("roomPlanTool.title"), fields: [
                .init(key: "roomCoaching", title: RuntimeL10n.appleNative("roomPlanTool.coaching"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "roomModel", title: RuntimeL10n.appleNative("roomPlanTool.model"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "on", title: RuntimeL10n.appleNative("visionKitTool.enabled")),
                        .init(id: "off", title: RuntimeL10n.appleNative("visionKitTool.disabled"))
                    ]),
                .init(key: "roomExports", title: RuntimeL10n.appleNative("roomPlanTool.exports"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "none", title: RuntimeL10n.appleNative("roomPlanTool.noExports")),
                        .init(id: "native_json", title: "JSON"),
                        .init(id: "usdz", title: "USDZ"),
                        .init(id: "both", title: RuntimeL10n.appleNative("roomPlanTool.bothExports"))
                    ]),
                .init(key: "roomUSDMode", title: RuntimeL10n.appleNative("roomPlanTool.usdMode"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "mesh", title: RuntimeL10n.appleNative("roomPlanTool.mesh")),
                        .init(id: "parametric", title: RuntimeL10n.appleNative("roomPlanTool.parametric"))
                    ]),
                .init(key: "roomTimeoutMode", title: RuntimeL10n.appleNative("roomPlanTool.timeout"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                        .init(id: "native", title: RuntimeL10n.appleNative("visionKitTool.nativeDefaults")),
                        .init(id: "replace", title: RuntimeL10n.appleNative("roomPlanTool.chooseTimeout"))
                    ]),
                .init(key: "roomTimeoutSeconds", title: RuntimeL10n.appleNative("roomPlanTool.timeoutSeconds"),
                    kind: .number, minimum: 0,
                    maximum: HanlinAppleRoomPlanBudget.standard.maximumCaptureSeconds)
            ])
        ])
    }

    static var visionKitAndRoomPlanComposer: HanlinComposerConfiguration {
        .init(panels: visionKitComposer.panels + roomPlanComposer.panels)
    }

    /// The existing bubble contains both native families. Validate all supplied
    /// keys, then pass each original adapter only its own declared settings.
    static func applyVisionKitAndRoomPlanComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard visionKitAndRoomPlanComposer.validationIssues(for: .object(configuration)).isEmpty else {
            throw HanlinHostServiceError.invalidRequest("Select valid native scanner settings.")
        }
        let isRoom = operationID.hasPrefix("roomplan.")
        let definition = isRoom ? roomPlanComposer : visionKitComposer
        let keys = Set(definition.panels.flatMap(\.fields).map(\.key))
        var selected: HanlinObject<HanlinJSONValue> = [:]
        for key in keys { selected[key] = configuration[key] }
        if isRoom {
            try applyRoomPlanComposer(configuration: selected, operationID: operationID, parameters: &parameters)
        } else {
            try applyVisionKitComposer(configuration: selected, operationID: operationID, parameters: &parameters)
        }
    }

    static func roomPlanRequest(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> HanlinAppleRoomPlanRequest {
        try HanlinSystemServicesBroker.roomPlanRequest(operationID: operationID,
            parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                .canonicalJSONData(limits: .unbounded), as: UTF8.self))
    }

    static func applyRoomPlanComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard HanlinAppleRoomPlanOperation.allCases.contains(where: { $0.operationID == operationID }),
              roomPlanComposer.validationIssues(for: .object(configuration)).isEmpty else {
            throw HanlinHostServiceError.invalidRequest("Select a valid original room capture operation and settings.")
        }
        if operationID == HanlinAppleRoomPlanOperation.capabilities.operationID { return }
        var candidate = parameters
        for (setting, key) in [("roomCoaching", "isCoachingEnabled"), ("roomModel", "isModelEnabled")] {
            switch configuration[setting] ?? .string("model") {
            case .null, .string("model"): break
            case .string("native"): candidate[key] = nil
            case .string("on"): candidate[key] = .bool(true)
            case .string("off"): candidate[key] = .bool(false)
            default: throw HanlinHostServiceError.invalidRequest("Select a native room capture control setting.")
            }
        }
        switch configuration["roomExports"] ?? .string("model") {
        case .null, .string("model"): break
        case .string("none"):
            candidate["exportFormats"] = .array([])
            candidate["usdMode"] = nil
        case .string("native_json"):
            candidate["exportFormats"] = .array([.string("native_json")])
            candidate["usdMode"] = nil
        case .string("usdz"): candidate["exportFormats"] = .array([.string("usdz")])
        case .string("both"): candidate["exportFormats"] = .array([.string("native_json"), .string("usdz")])
        default: throw HanlinHostServiceError.invalidRequest("Select the native room export formats.")
        }
        switch configuration["roomUSDMode"] ?? .string("model") {
        case .null, .string("model"): break
        case .string("native"): candidate["usdMode"] = nil
        case .string("mesh"): candidate["usdMode"] = .string("mesh")
        case .string("parametric"): candidate["usdMode"] = .string("parametric")
        default: throw HanlinHostServiceError.invalidRequest("Select a native USD export mode.")
        }
        switch configuration["roomTimeoutMode"] ?? .string("model") {
        case .null, .string("model"): break
        case .string("native"): candidate["timeoutSeconds"] = nil
        case .string("replace"):
            guard let value = configuration["roomTimeoutSeconds"], value != .null else {
                throw HanlinHostServiceError.invalidRequest("Supply a room capture timeout.")
            }
            candidate["timeoutSeconds"] = value
        default: throw HanlinHostServiceError.invalidRequest("Select a native capture timeout mode.")
        }
        // The shared native decoder decides validity before any caller mutation.
        _ = try roomPlanRequest(operationID: operationID, parameters: candidate)
        parameters = candidate
    }

    static func roomPlanSessionRequired(_ request: HanlinAppleRoomPlanRequest) throws -> NativeToolResult {
        guard request.operation == .captureRoom else {
            throw HanlinHostServiceError.invalidRequest("A passive capability read has no room capture continuation.")
        }
        guard HanlinSystemServicesBroker.roomPlanHostIsInstalled else {
            throw HanlinHostServiceError.invalidCallerContext("Native RoomPlan capture is unavailable on this platform.")
        }
        let route = try HanlinAppleVisionKitRoute.roomPlanRoute(request: request)
        let message = RuntimeL10n.appleNative("roomPlanTool.continuation")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"), "operationID": .string(request.operation.operationID),
            "operationExecuted": .bool(false), "cameraStarted": .bool(false),
            "captureSessionCreated": .bool(false), "automaticRetryAllowed": .bool(false),
            "continuationScope": .string("nativeApplicationSession"), "message": .string(message)
        ])
        return NativeToolResult(
            modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("roomPlanTool.title"),
                body: message, systemImage: "viewfinder",
                actions: [.init(type: .openAppRoute, title: RuntimeL10n.appleNative("roomPlanTool.openScreen"),
                    systemImage: "viewfinder", route: route)], allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "allowed",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
    }

    static func roomPlanResultBlocks(json: String) throws -> [NativeUIBlock] {
        let value = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinAppleRoomPlanCapabilities.self, from: Data(json.utf8))
        func row(_ id: String, _ title: String, _ available: Bool) -> NativeUIKeyValue {
            .init(id: id, key: RuntimeL10n.appleNative(title),
                value: RuntimeL10n.appleNative(available ? "visionKitNative.available" : "visionKitNative.unavailable"))
        }
        return [.init(type: .card, title: RuntimeL10n.appleNative("roomPlanTool.availability"),
            body: RuntimeL10n.appleNative("roomPlanTool.capabilityHint"), systemImage: "viewfinder",
            keyValues: [
                row("platform", "roomPlanTool.platform", value.platformSupported),
                row("hardware", "roomPlanTool.hardware", value.hardwareSupported),
                row("usage-description", "roomPlanTool.cameraConfigured", value.cameraUsageDescriptionPresent),
                .init(id: "camera-authorization", key: RuntimeL10n.appleNative("visionKitNative.cameraPermission"),
                    value: RuntimeL10n.appleNative("roomPlanTool.authorization." + value.cameraAuthorization.rawValue)),
                .init(id: "exports", key: RuntimeL10n.appleNative("roomPlanTool.exports"),
                    value: value.exportFormats.map(\.rawValue).joined(separator: ", "))
            ], allowsExpansion: true)]
    }
}
