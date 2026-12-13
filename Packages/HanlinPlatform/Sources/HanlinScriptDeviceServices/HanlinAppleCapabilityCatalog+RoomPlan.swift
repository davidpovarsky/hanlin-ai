import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Original-family descriptors only. Registration stays with the global owner.
    public static var roomPlanOperations: [HanlinAppleCapabilityDescriptor] {
        let decimal: [String: Any] = ["type": "string", "pattern": #"^(?:0|-?[1-9][0-9]*)$"#]
        let bytes: [String: Any] = ["type": "string", "pattern": #"^(?:0|[1-9][0-9]*)$"#]
        let uuid: [String: Any] = ["type": "string", "format": "uuid"]
        let number: [String: Any] = ["type": "number"]
        func array(_ item: [String: Any], count: Int? = nil) -> [String: Any] {
            var value: [String: Any] = ["type": "array", "items": item]
            if let count { value["minItems"] = count; value["maxItems"] = count }
            return value
        }
        let vector = array(number, count: 3)
        let transform = array(array(number, count: 4), count: 4)
        let confidence: [String: Any] = ["type": "string", "enum": HanlinAppleRoomPlanConfidence.allCases.map(\.rawValue)]
        let error = object(["domain": string, "code": decimal], required: ["domain", "code"])
        let angle = object(["value": number, "unitSymbol": string], required: ["value", "unitSymbol"])
        let curve = object(["center": array(number, count: 2), "radiusMetres": number,
                            "startAngle": angle, "endAngle": angle],
                           required: ["center", "radiusMetres", "startAngle", "endAngle"])
        var surface = object([
            "identifier": uuid, "parentIdentifier": uuid,
            "category": ["type": "string", "enum": ["wall", "opening", "window", "door", "floor", "unknown"]],
            "confidence": confidence, "dimensionsMetres": vector, "transformColumns": transform,
            "story": decimal, "completedEdges": ["type": "array", "uniqueItems": true,
                "items": ["type": "string", "enum": ["top", "right", "bottom", "left", "unknown"]]],
            "doorIsOpen": boolean, "curve": curve, "polygonCorners": array(vector)
        ], required: ["identifier", "category", "confidence", "dimensionsMetres", "transformColumns",
                      "story", "completedEdges", "polygonCorners"])
        surface["allOf"] = [[
            "if": ["properties": ["category": ["const": "door"]], "required": ["category"]],
            "then": ["required": ["doorIsOpen"]],
            "else": ["not": ["required": ["doorIsOpen"]]]
        ]]
        let attribute = object(["shortIdentifier": string, "rawValue": string], required: ["shortIdentifier", "rawValue"])
        let roomObject = object([
            "identifier": uuid, "parentIdentifier": uuid,
            "category": ["type": "string", "enum": ["storage", "refrigerator", "stove", "bed", "sink", "washerDryer",
                "toilet", "bathtub", "oven", "dishwasher", "table", "sofa", "chair", "fireplace", "television", "stairs", "unknown"]],
            "confidence": confidence, "dimensionsMetres": vector, "transformColumns": transform,
            "story": decimal, "attributes": array(attribute)
        ], required: ["identifier", "category", "confidence", "dimensionsMetres", "transformColumns", "story", "attributes"])
        let section = object(["label": string, "center": vector, "story": decimal], required: ["label", "center", "story"])
        let room = object([
            "identifier": uuid, "version": decimal, "story": decimal,
            "coordinateSpace": ["type": "string", "const": "native_ar_world_column_major"],
            "lengthUnit": ["type": "string", "const": "metre"],
            "walls": array(surface), "doors": array(surface), "windows": array(surface),
            "openings": array(surface), "floors": array(surface), "objects": array(roomObject), "sections": array(section)
        ], required: ["identifier", "version", "story", "coordinateSpace", "lengthUnit",
                      "walls", "doors", "windows", "openings", "floors", "objects", "sections"])
        var export = object([
            "format": ["type": "string", "enum": HanlinAppleRoomPlanExportFormat.allCases.map(\.rawValue)],
            "state": ["type": "string", "enum": HanlinAppleRoomPlanExportState.allCases.map(\.rawValue)],
            "nativeEncodingCompleted": boolean, "commitAttempted": boolean, "byteCount": bytes,
            "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"], "fileURL": ["type": "string", "format": "uri"], "error": error
        ], required: ["format", "state", "nativeEncodingCompleted", "commitAttempted"])
        export["allOf"] = [
            ["if": ["properties": ["state": ["const": "committed"]], "required": ["state"]],
             "then": ["required": ["byteCount", "sha256"], "not": ["required": ["error"]],
                      "properties": ["nativeEncodingCompleted": ["const": true], "commitAttempted": ["const": true]]]],
            ["if": ["properties": ["state": ["const": "not_started"]], "required": ["state"]],
             "then": ["properties": ["nativeEncodingCompleted": ["const": false], "commitAttempted": ["const": false]],
                      "not": ["anyOf": [["required": ["fileURL"]], ["required": ["byteCount"]],
                                       ["required": ["sha256"]], ["required": ["error"]]]]]],
            ["if": ["properties": ["state": ["const": "failed"]], "required": ["state"]],
             "then": ["required": ["error"], "not": ["required": ["fileURL"]]]]
        ]
        let flags = ["startRequested", "nativeStartObserved", "stopRequested", "nativeEndObserved",
                     "nativeProcessingAccepted", "nativeProcessingCompleted", "cleanupDeadlineExpired",
                     "dismissalCompleted", "cancellationObserved"]
        var resultFields: [String: Any] = [
            "operation": ["type": "string", "const": "capture_room"],
            "termination": ["type": "string", "enum": HanlinAppleRoomPlanTermination.allCases.map(\.rawValue)],
            "startedAt": ["type": "string", "format": "date-time"], "finishedAt": ["type": "string", "format": "date-time"],
            "room": room, "exports": ["type": "array", "maxItems": 2, "items": export],
            "nativeError": error, "contextError": error, "projectionError": error,
            "automaticRetryAllowed": ["type": "boolean", "const": false]
        ]
        for flag in flags { resultFields[flag] = boolean }
        var result = object(resultFields, required: flags + ["operation", "termination", "startedAt", "finishedAt",
                                                             "exports", "automaticRetryAllowed"])
        result["allOf"] = [
            ["if": ["properties": ["termination": ["const": "completed"]], "required": ["termination"]],
             "then": ["properties": ["nativeProcessingAccepted": ["const": true], "nativeProcessingCompleted": ["const": true]]]],
            ["if": ["required": ["room"]],
             "then": ["properties": ["termination": ["const": "completed"], "nativeProcessingCompleted": ["const": true]]]],
            ["if": ["required": ["contextError"]],
             "then": ["not": ["required": ["room"]], "properties": [
                "exports": ["items": ["not": ["required": ["fileURL"]]]]]],
             "else": ["properties": ["exports": ["items": [
                "if": ["properties": ["state": ["const": "committed"]], "required": ["state"]],
                "then": ["required": ["fileURL"]]
             ]]]]],
            ["if": ["required": ["projectionError"]], "then": ["not": ["required": ["room"]]]]
        ]
        let capabilities = object([
            "platformSupported": boolean, "hardwareSupported": boolean,
            "cameraAuthorization": ["type": "string", "enum": HanlinAppleRoomPlanCameraAuthorization.allCases.map(\.rawValue)],
            "cameraUsageDescriptionPresent": boolean, "minimumIOSVersion": ["type": "string", "const": "17.0"],
            "requiresPhysicalDevice": ["type": "boolean", "const": true],
            "requiresCurrentUISession": ["type": "boolean", "const": true],
            "requiresExplicitStart": ["type": "boolean", "const": true],
            "captureSessionCreated": ["type": "boolean", "const": false],
            "exportFormats": ["type": "array", "uniqueItems": true,
                              "items": ["type": "string", "enum": HanlinAppleRoomPlanExportFormat.allCases.map(\.rawValue)]]
        ], required: ["platformSupported", "hardwareSupported", "cameraAuthorization", "cameraUsageDescriptionPresent",
                      "minimumIOSVersion", "requiresPhysicalDevice", "requiresCurrentUISession", "requiresExplicitStart",
                      "captureSessionCreated", "exportFormats"])
        return HanlinAppleRoomPlanOperation.allCases.map { operation in
            let passive = operation == .capabilities
            var request: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            if !passive {
                request["isCoachingEnabled"] = boolean; request["isModelEnabled"] = boolean
                request["exportFormats"] = ["type": "array", "maxItems": 2, "uniqueItems": true,
                    "items": ["type": "string", "enum": HanlinAppleRoomPlanExportFormat.allCases.map(\.rawValue)]]
                request["usdMode"] = ["type": "string", "enum": HanlinAppleRoomPlanUSDMode.allCases.map(\.rawValue)]
                request["timeoutSeconds"] = ["type": "number", "exclusiveMinimum": 0,
                    "description": "Finite capture wait bounded by the trusted configurable work policy."]
            }
            var requestSchema = object(request, required: ["operation"])
            if !passive {
                requestSchema["allOf"] = [[
                    "if": ["required": ["usdMode"]],
                    "then": ["required": ["exportFormats"], "properties": [
                        "exportFormats": ["contains": ["const": "usdz"]]]]
                ]]
            }
            var entry = descriptor(operationID: operation.operationID, family: "roomplan", framework: "RoomPlan",
                english: passive ? "Read room capture availability" : "Scan a room using the native camera view",
                hebrew: passive ? "בדיקת זמינות סריקת חדר" : "סריקת חדר בתצוגת המצלמה המקורית",
                request: requestSchema, response: passive ? capabilities : result,
                swiftSymbol: passive ? "HanlinAppleVisionService.roomPlanCapabilities()" :
                    "HanlinAppleVisionService.captureRoom(_:presentation:outputURLs:budget:progress:) async throws -> HanlinAppleRoomPlanResult",
                sourceFile: "HanlinAppleVisionService+RoomPlan.swift", sideEffect: passive ? "read" : "presentUI",
                limitations: [
                    "This additive family requires original-owner global registration and original Host operation/camera/files authority. Source alone is NOT_EXPOSED to AI or MiniApps.",
                    "Passive availability reads native support and current camera status without constructing a view, RoomCaptureSession or ARSession, or requesting permission.",
                    "Capture requires actual supported physical iOS/iPadOS17+ hardware, a real Camera usage description and an original visible Swift presentation context.",
                    "The original RoomCaptureView supplies AR graphics/coaching and native post-processing. Only an explicit visible Controls.start invokes its original session.run; stop is explicit and pauses that AR session.",
                    "Synchronous delegate decisions use call-local locked value state; immutable native results cross to MainActor without assuming Apple's callback queue.",
                    "Dimensions remain native metres, matrices remain column-major AR world transforms, confidence and object/surface semantics remain native. No inferred area, measurement accuracy or physical success is reported.",
                    "Exact native story/version integers use decimal strings. Native JSON export uses CapturedRoom's original Codable representation; USDZ uses its original public export API.",
                    "JSON never contains output paths, grants, budgets or UI identity. Swift-only new destinations use original exclusive resource staging and commits, then original Host FileService registration.",
                    "Native synchronous encode/export cannot be interrupted or given a hard allocation deadline. One owned worker is joined before staging cleanup; bounded projection/output policies are checked at their actual possible boundaries.",
                    "Cancellation/context loss preserves the first termination and actual committed export facts; geometry and locators are redacted after revocation. Automatic retry/restart is never allowed.",
                    "A missing native end/processing callback is recorded with cleanupDeadlineExpired; physical completion is never inferred from a stop request or simulator compilation.",
                    "This single-room leaf does not implement StructureBuilder multiroom merging, custom ModelProvider assets or a parallel RealityKit editor. Signed hardware/UI/App/MiniApp acceptance remains separate."
                ],
                examples: [.init(consumer: "swift", language: "swift",
                    code: passive ?
                        "let facts = await HanlinAppleVisionService().roomPlanCapabilities()" :
                        "let request = try HanlinAppleRoomPlanRequest.decode(requestJSON)\n// Original visible NativeApp action and original FileService-authorized new destinations.\nlet receipt = try await HanlinAppleVisionService().captureRoom(request, presentation: originalPresentation, outputURLs: originalNewDestinations)",
                    verification: "NOT_RUN")])
            entry.frameworks = ["RoomPlan", "ARKit", "RealityKit", "UIKit", "AVFoundation", "Foundation"]
            entry.allowedContexts = ["mainApplication"]
            entry.requiresForeground = !passive
            entry.mayRequestSystemPermission = !passive
            entry.usageDescriptions = passive ? [] : ["NSCameraUsageDescription"]
            entry.presentation = ["activity": "roomplan", "result": passive ? "actual native availability" : "native room and export receipts",
                                  "composer": "original visible NativeApp continuation",
                                  "open": "Native room view and scoped file outputs; no fabricated Room URL."]
            entry.verification["source"] = "authored"
            entry.exposure["sdk"] = "nativeSurfaceOnly"
            entry.documentationURLs = ["https://developer.apple.com/documentation/roomplan",
                "https://developer.apple.com/documentation/roomplan/roomcaptureview",
                "https://developer.apple.com/documentation/roomplan/roomcaptureviewdelegate",
                "https://developer.apple.com/documentation/roomplan/capturedroom"]
            return entry
        }
    }
}
