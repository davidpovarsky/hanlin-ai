#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(RoomPlan) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("RoomPlan original VisionKit tool and explicit continuation", .serialized)
struct HanlinAppleRoomPlanToolIntegrationTests {
    private func context(composer: HanlinJSONValue? = nil) -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            composerConfiguration: composer, attachmentResolver: { _ in
                Issue.record("A room capture continuation must never read an input attachment.")
                return Data()
            })
    }

    private func requireOriginalCatalog() throws {
        for operation in HanlinAppleRoomPlanOperation.allCases {
            let value = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
                "Compose the original RoomPlan catalog descriptors before this App gate.")
            #expect(value.family == "roomplan")
        }
    }

    private func object(_ json: String) throws -> HanlinObject<HanlinJSONValue> {
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            throw HanlinHostServiceError.invalidRequest("Test fixture requires an object.")
        }
        return value
    }

    @Test(arguments: ["defaults", "empty", "exports"])
    func captureOnlyReturnsTheOriginalRoomRouteWithImmutableOptions(_ example: String) async throws {
        try requireOriginalCatalog()
        let parameters: String = switch example {
        case "empty": #"{"isCoachingEnabled":false,"isModelEnabled":false,"exportFormats":[]}"#
        case "exports": #"{"exportFormats":["usdz","native_json"],"usdMode":"parametric","timeoutSeconds":0.25}"#
        default: "{}"
        }
        let result = await AppleNativeTool(kind: .visionKit).execute(
            argumentsJSON: #"{"operationID":"roomplan.capture_room","parameters":\#(parameters)}"#,
            context: context())
        #expect(result.outcome == .rejectedByAvailability)
        let receipt = try object(result.modelText)
        #expect(receipt["operationID"] == .string("roomplan.capture_room"))
        #expect(receipt["operationExecuted"] == .bool(false) && receipt["cameraStarted"] == .bool(false))
        #expect(receipt["captureSessionCreated"] == .bool(false) && receipt["automaticRetryAllowed"] == .bool(false))
        #expect(receipt["continuationScope"] == .string("nativeApplicationSession"))
        let actions = result.uiBlocks.flatMap(\.actions)
        #expect(actions.count == 1 && actions.first?.type == .openAppRoute)
        let route = try #require(actions.first?.route)
        #expect(HanlinAppleVisionKitRoute.isRoomPlanRoute(route))
        #expect(route.appID == HanlinAppleVisionKitRoute.appID)
        #expect(route.screen == HanlinAppleVisionKitRoute.roomPlanScreen)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        let decoded = try #require(try HanlinAppleVisionKitRoute.roomPlanRequest(from: route))
        let expected = try HanlinSystemServicesBroker.roomPlanRequest(operationID: "roomplan.capture_room",
            parametersJSON: parameters)
        #expect(decoded == expected)
        #expect(result.uiBlocks.allSatisfy { $0.file == nil && $0.imageURL == nil && $0.embeddedImageBase64 == nil })
    }

    @Test(arguments: [
        #"{"operationID":"roomplan.capture_room","inputAttachments":["not-issued"]}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"outputPath":"/tmp/room.usdz"}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"maximumOutputBytes":1}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"presenter":{}}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"grant":"camera"}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"operation":"capabilities"}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"isCoachingEnabled":null}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"usdMode":"mesh"}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":{"exportFormats":["usdz","usdz"]}}"#,
        #"{"operationID":"roomplan.capture_room","parameters":[]}"#,
        #"{"operationID":"roomplan.capture_room","operationID":"roomplan.capture_room"}"#
    ])
    func invalidRoomArgumentsCannotNavigateOrReadResources(_ json: String) async throws {
        try requireOriginalCatalog()
        let result = await AppleNativeTool(kind: .visionKit).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(result.uiBlocks.flatMap(\.actions).allSatisfy { $0.route == nil })
    }

    @Test func sharedOuterWireLimitRejectsBeforeAnyContinuation() async {
        let maximum = max(HanlinAppleVisionKitBudget.standard.maximumRequestBytes,
                          HanlinAppleRoomPlanBudget.standard.maximumWireBytes)
        let json = #"{"operationID":"roomplan.capture_room"}"# + String(repeating: " ", count: maximum + 4_097)
        let result = await AppleNativeTool(kind: .visionKit).execute(argumentsJSON: json, context: context())
        #expect(result.isError && result.uiBlocks.flatMap(\.actions).allSatisfy { $0.route == nil })
    }

    @Test func originalCombinedSchemaContainsNativeRoomFieldsAndNoAuthorityOrResources() throws {
        try requireOriginalCatalog()
        let tool = AppleNativeTool(kind: .visionKit)
        #expect(tool.name == "apple_visionkit")
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operationID", "parameters"])
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let fields = try #require(parameters["properties"] as? [String: Any])
        for key in ["isCoachingEnabled", "isModelEnabled", "exportFormats", "usdMode", "timeoutSeconds"] {
            #expect(fields[key] != nil)
        }
        for key in ["budget", "grant", "outputPath", "outputURLs", "presenter"] { #expect(fields[key] == nil) }
        #expect(fields["output"] != nil && fields["qualityLevel"] != nil)
    }

    @Test func combinedDefaultsPreserveTheOriginalRoomRequestExactly() throws {
        try AppleNativeTool.visionKitAndRoomPlanComposer.validateDefinition()
        guard case let .object(configuration) = AppleNativeTool.visionKitAndRoomPlanComposer.defaultValues else {
            Issue.record("Expected original composer defaults."); return
        }
        var parameters = try object(#"{"isCoachingEnabled":false,"isModelEnabled":true,"exportFormats":["usdz","native_json"],"usdMode":"mesh","timeoutSeconds":0.75}"#)
        let before = parameters
        try AppleNativeTool.applyVisionKitAndRoomPlanComposer(configuration: configuration,
            operationID: "roomplan.capture_room", parameters: &parameters)
        #expect(parameters == before)
    }

    @Test(arguments: ["native", "off"])
    func explicitNativeDefaultAndFalseAreDistinct(_ selection: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["isCoachingEnabled": .bool(true), "isModelEnabled": .bool(true)]
        try AppleNativeTool.applyRoomPlanComposer(configuration: ["roomCoaching": .string(selection), "roomModel": .string(selection)],
            operationID: "roomplan.capture_room", parameters: &parameters)
        let request = try AppleNativeTool.roomPlanRequest(operationID: "roomplan.capture_room", parameters: parameters)
        #expect(request.isCoachingEnabled == (selection == "off" ? false : nil))
        #expect(request.isModelEnabled == (selection == "off" ? false : nil))
    }

    @Test func explicitNoExportClearsEarlierUSDModeWithoutStartingAnything() throws {
        var parameters = try object(#"{"exportFormats":["usdz"],"usdMode":"parametric","timeoutSeconds":3}"#)
        try AppleNativeTool.applyRoomPlanComposer(
            configuration: ["roomExports": .string("none"), "roomTimeoutMode": .string("native")],
            operationID: "roomplan.capture_room", parameters: &parameters)
        let value = try AppleNativeTool.roomPlanRequest(operationID: "roomplan.capture_room", parameters: parameters)
        #expect(value.exportFormats == [] && value.usdMode == nil && value.timeoutSeconds == nil)
    }

    @Test func explicitRoomExportsAndTimeoutUseTheSameNativeDecoder() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyRoomPlanComposer(configuration: [
            "roomExports": .string("both"), "roomUSDMode": .string("mesh"),
            "roomTimeoutMode": .string("replace"), "roomTimeoutSeconds": .integer(3)
        ], operationID: "roomplan.capture_room", parameters: &parameters)
        let value = try AppleNativeTool.roomPlanRequest(operationID: "roomplan.capture_room", parameters: parameters)
        #expect(value.exportFormats == [.nativeJSON, .usdz] && value.usdMode == .mesh && value.timeoutSeconds == 3)
    }

    @Test(arguments: ["contradictory", "missingTimeout", "zeroTimeout", "authority"])
    func invalidComposerCombinationPreservesTheOriginalParameters(_ example: String) throws {
        let configuration: HanlinObject<HanlinJSONValue> = switch example {
        case "contradictory": ["roomExports": .string("none"), "roomUSDMode": .string("mesh")]
        case "missingTimeout": ["roomTimeoutMode": .string("replace")]
        case "zeroTimeout": ["roomTimeoutMode": .string("replace"), "roomTimeoutSeconds": .integer(0)]
        default: ["grant": .string("camera")]
        }
        var parameters: HanlinObject<HanlinJSONValue> = ["isCoachingEnabled": .bool(false)]
        let before = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applyVisionKitAndRoomPlanComposer(configuration: configuration,
                operationID: "roomplan.capture_room", parameters: &parameters)
        }
        #expect(parameters == before)
    }

    @Test func combinedPanelsNeverLeakRoomFieldsIntoDocumentScanningOrDocumentFieldsIntoRooms() throws {
        let configuration: HanlinObject<HanlinJSONValue> = [
            "output": .string("pdf"), "imageFormat": .string("png"), "roomCoaching": .string("off")
        ]
        var document: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyVisionKitAndRoomPlanComposer(configuration: configuration,
            operationID: "visionkit.scan_document", parameters: &document)
        #expect(document["output"] == .string("pdf") && document["imageFormat"] == .string("png"))
        #expect(document["isCoachingEnabled"] == nil)
        _ = try AppleNativeTool.visionKitRequest(operationID: "visionkit.scan_document", parameters: document)
        var room: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyVisionKitAndRoomPlanComposer(configuration: configuration,
            operationID: "roomplan.capture_room", parameters: &room)
        #expect(room["isCoachingEnabled"] == .bool(false) && room["output"] == nil && room["imageFormat"] == nil)
        _ = try AppleNativeTool.roomPlanRequest(operationID: "roomplan.capture_room", parameters: room)
    }

    @Test(arguments: ["payload", "duplicate", "operation", "screen", "app"])
    func originalRouteRejectsAuthorityOrWrongIdentityBeforePresentation(_ example: String) throws {
        let valid = try HanlinAppleRoomPlanRequest(operation: .captureRoom).encodedJSON()
        let json: String = switch example {
        case "duplicate": #"{"operation":"capture_room","operation":"capture_room"}"#
        case "operation": #"{"operation":"capabilities"}"#
        default: valid
        }
        var payload = ["requestJSON": json]
        if example == "payload" { payload["grant"] = "camera" }
        let route = NativeAppRoute(appID: example == "app" ? "another.app" : HanlinAppleVisionKitRoute.appID,
            screen: example == "screen" ? HanlinAppleVisionKitRoute.screen : HanlinAppleVisionKitRoute.roomPlanScreen,
            payload: .dictionary(payload))
        #expect(throws: (any Error).self) { try HanlinAppleVisionKitRoute.roomPlanRequest(from: route) }
        #expect(HanlinAppleVisionKitRoute.isRoomPlanRoute(route) == !["app", "screen"].contains(example))
    }

    @Test func capabilityCardKeepsPlatformHardwareAndCameraFactsSeparateWithoutAnAction() throws {
        let facts = HanlinAppleRoomPlanCapabilities(platformSupported: true, hardwareSupported: false,
            cameraAuthorization: .notDetermined, cameraUsageDescriptionPresent: true)
        let blocks = try AppleNativeTool.roomPlanResultBlocks(
            json: String(decoding: try JSONEncoder().encode(facts), as: UTF8.self))
        let rows = blocks.flatMap(\.keyValues)
        #expect(rows.first { $0.id == "platform" }?.value == RuntimeL10n.appleNative("visionKitNative.available"))
        #expect(rows.first { $0.id == "hardware" }?.value == RuntimeL10n.appleNative("visionKitNative.unavailable"))
        #expect(rows.first { $0.id == "camera-authorization" }?.value == RuntimeL10n.appleNative("roomPlanTool.authorization.not_determined"))
        #expect(blocks.flatMap(\.actions).isEmpty)
    }
}
#endif
