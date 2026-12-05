#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
import Foundation
import Testing
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@Suite("Original VisionKit Tool and native continuation", .serialized)
@MainActor
struct HanlinAppleVisionKitToolIntegrationTests {
    private func context(composer: HanlinJSONValue? = nil) -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            composerConfiguration: composer, attachmentResolver: { _ in
                Issue.record("A scanner continuation must not resolve or create an input resource.")
                return Data()
            })
    }

    @Test(arguments: ["scan_document", "scan_data"])
    func scanningReturnsOnlyTheOriginalExplicitNativeRoute(_ operation: String) async throws {
        let parameters = operation == "scan_document"
            ? #"{"output":"pdf","imageFormat":"jpeg","imageCompressionQuality":0.8}"#
            : #"{"dataTypes":["text"],"textLanguages":["he"],"recognizesMultipleItems":false}"#
        let json = #"{"operationID":"visionkit.\#(operation)","parameters":\#(parameters)}"#
        let result = await AppleNativeTool(kind: .visionKit).execute(argumentsJSON: json, context: context())
        #expect(result.outcome == .rejectedByAvailability)
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(result.modelText.utf8), limits: .unbounded) else {
            Issue.record("Expected the actual continuation acknowledgement"); return
        }
        #expect(value["operationExecuted"] == .bool(false) && value["cameraStarted"] == .bool(false))
        #expect(value["automaticRetryAllowed"] == .bool(false))
        #expect(value["continuationScope"] == .string("nativeApplicationSession"))
        let actions = result.uiBlocks.flatMap(\.actions)
        #expect(actions.count == 1 && actions.first?.type == .openAppRoute)
        let route = try #require(actions.first?.route)
        #expect(route.appID == HanlinAppleVisionKitRoute.appID && route.screen == HanlinAppleVisionKitRoute.screen)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        let request = try #require(try HanlinAppleVisionKitRoute.request(from: route))
        switch request {
        case .document(let value):
            #expect(operation == "scan_document" && value.output == .pdf && value.imageCompressionQuality == 0.8)
        case .data(let value):
            #expect(operation == "scan_data" && value.textLanguages == ["he"] && value.recognizesMultipleItems == false)
        }
        #expect(result.uiBlocks.allSatisfy { $0.file == nil && $0.imageURL == nil && $0.embeddedImageBase64 == nil })
    }

    @Test(arguments: ["attachment", "unknownField", "mismatch", "policy", "otherFamily", "wrongType"])
    func invalidRequestsHaveNoActionAndReadNoResource(_ example: String) async throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        if example == "unknownField" { parameters["presenter"] = .object(["canPresentUI": .bool(true)]) }
        if example == "mismatch" { parameters["operation"] = .string("scan_data") }
        if example == "policy" { parameters["maximumDocumentPages"] = .integer(100) }
        if example == "wrongType" { parameters["output"] = .null }
        var fields: HanlinObject<HanlinJSONValue> = [
            "operationID": .string(example == "otherFamily" ? "vision.recognize_text" : "visionkit.scan_document"),
            "parameters": .object(parameters)
        ]
        if example == "attachment" { fields["inputAttachments"] = .array([.string("not-issued")]) }
        let json = String(decoding: try HanlinJSONValue.object(fields).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let result = await AppleNativeTool(kind: .visionKit).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(result.uiBlocks.flatMap(\.actions).allSatisfy { $0.route == nil })
    }

    @Test func originalOuterWireBudgetRejectsBeforeAnyNavigation() async {
        let json = #"{"operationID":"visionkit.scan_document"}"#
            + String(repeating: " ", count: HanlinAppleVisionKitBudget.standard.maximumRequestBytes + 4_097)
        let result = await AppleNativeTool(kind: .visionKit).execute(argumentsJSON: json, context: context())
        #expect(result.isError && result.uiBlocks.flatMap(\.actions).allSatisfy { $0.route == nil })
    }

    @Test func capabilityCardPreservesActualSupportAvailabilityAndAuthorizationSeparately() throws {
        // A projection fixture only, not a camera or permission observation.
        let json = #"{"operation":"capabilities","documentCameraSupported":true,"dataScannerSupported":true,"dataScannerAvailable":false,"cameraAuthorization":"notDetermined","supportedTextRecognitionLanguages":["he","en-US"],"supportedBarcodeSymbologies":["QR"],"documentCameraHasNativePageLimit":false,"requiresExplicitPresentation":true,"liveScannerRequiresExplicitStart":true}"#
        let blocks = try AppleNativeTool.visionKitResultBlocks(json: json)
        let rows = blocks.flatMap(\.keyValues)
        #expect(rows.first { $0.id == "document-camera" }?.value == RuntimeL10n.appleNative("visionKitNative.available"))
        #expect(rows.first { $0.id == "data-scanner-available" }?.value == RuntimeL10n.appleNative("visionKitNative.unavailable"))
        #expect(rows.first { $0.id == "camera-authorization" }?.value == RuntimeL10n.appleNative("visionKitNative.authorization.notDetermined"))
        #expect(rows.first { $0.id == "text-languages" }?.value == "he, en-US")
        #expect(rows.first { $0.id == "barcode-symbologies" }?.value == "QR")
        #expect(blocks.flatMap(\.actions).isEmpty)
    }

    @Test func installedSchemaUsesOnlyNativeOperationsAndNoResourceOrAuthorityFields() throws {
        let tool = AppleNativeTool(kind: .visionKit)
        #expect(tool.name == "apple_visionkit")
        let function = try #require(tool.openAIToolSchema()["function"] as? [String: Any])
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operationID", "parameters"])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(Set(ids) == Set(HanlinAppleVisionKitOperation.allCases.map { "visionkit." + $0.rawValue } +
            HanlinAppleRoomPlanOperation.allCases.map(\.operationID)))
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let native = try #require(parameters["properties"] as? [String: Any])
        #expect(native["output"] != nil && native["qualityLevel"] != nil && native["textContentType"] != nil)
        #expect(native["presenter"] == nil && native["inputPath"] == nil && native["maximumDocumentPages"] == nil)
        #expect(HanlinHostCapabilityAuthority.canonicalCapabilityID("visionkit") == "camera")
    }

    @Test func originalModuleAndProviderAreRegisteredExactlyOnce() {
        let id = HanlinAppleVisionKitRoute.appID
        #expect(BuiltinAppsIndex.modules().filter { $0.manifest.id == id }.count == 1)
        #expect(BuiltinCanonicalRegistrations.all.filter { $0.appID.rawValue == id }.count == 1)
        #expect(BuiltinCanonicalRegistrations.all.filter { $0.appID.rawValue == id }.count == 1)
        #expect(BuiltinAppsIndex.modules().first { $0.manifest.id == id }?.manifest.requiredCapabilities == ["camera", "files"])
    }

    @Test(arguments: ["visionkit.scan_document", "visionkit.scan_data"])
    func untouchedComposerPreservesOmittedAndExplicitNativeOptions(_ operationID: String) throws {
        try AppleNativeTool.visionKitComposer.validateDefinition()
        let fields = AppleNativeTool.visionKitComposer.panels.flatMap(\.fields)
        #expect(!fields.contains { $0.kind == .toggle })
        let original: HanlinObject<HanlinJSONValue> = operationID == "visionkit.scan_document"
            ? ["output": .string("pdf"), "imageFormat": .string("png")]
            : ["dataTypes": .array([.string("text")]), "recognizesMultipleItems": .bool(false)]
        var parameters = original
        guard case let .object(configuration) = AppleNativeTool.visionKitComposer.defaultValues else {
            Issue.record("Expected original Composer defaults"); return
        }
        try AppleNativeTool.applyVisionKitComposer(configuration: configuration,
            operationID: operationID, parameters: &parameters)
        #expect(parameters == original)
        var missing: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyVisionKitComposer(configuration: configuration,
            operationID: operationID, parameters: &missing)
        #expect(missing.isEmpty)
    }

    @Test func explicitDocumentOverridesPreserveTheNativeRequest() throws {
        var parameters: HanlinObject<HanlinJSONValue> = ["output": .string("images")]
        try AppleNativeTool.applyVisionKitComposer(configuration: [
            "output": .string("images_and_pdf"), "imageFormat": .string("jpeg"),
            "imageCompressionQuality": .number(0.6)
        ], operationID: "visionkit.scan_document", parameters: &parameters)
        guard case .document(let native) = try AppleNativeTool.visionKitRequest(
            operationID: "visionkit.scan_document", parameters: parameters) else {
            Issue.record("Expected original document options"); return
        }
        #expect(native.output == .imagesAndPDF && native.imageFormat == .jpeg && native.imageCompressionQuality == 0.6)
    }

    @Test func explicitLiveOverridesKeepFalseAndExactNativeNames() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyVisionKitComposer(configuration: [
            "dataTypes": .string("both"), "textLanguagesMode": .string("replace"), "textLanguages": .string("he, en-US"),
            "barcodeSymbologiesMode": .string("replace"), "barcodeSymbologies": .string("QR"), "qualityLevel": .string("accurate"),
            "recognizesMultipleItems": .string("off"), "isGuidanceEnabled": .string("on")
        ], operationID: "visionkit.scan_data", parameters: &parameters)
        guard case .data(let native) = try AppleNativeTool.visionKitRequest(
            operationID: "visionkit.scan_data", parameters: parameters) else {
            Issue.record("Expected original live options"); return
        }
        #expect(native.dataTypes == [.text, .barcode] && native.textLanguages == ["he", "en-US"])
        #expect(native.barcodeSymbologies == ["QR"] && native.recognizesMultipleItems == false)
        #expect(native.isGuidanceEnabled == true && native.isHighlightingEnabled == nil)
    }

    @Test(arguments: ["invalidCombination", "duplicateLanguage", "unknownKey"])
    func invalidComposerOverridesDoNotPartiallyMutateTheRequest(_ example: String) {
        let settings: HanlinObject<HanlinJSONValue>
        switch example {
        case "invalidCombination": settings = ["dataTypes": .string("barcode"), "textLanguagesMode": .string("replace"), "textLanguages": .string("he")]
        case "duplicateLanguage": settings = ["textLanguagesMode": .string("replace"), "textLanguages": .string("he,he")]
        default: settings = ["presenter": .string("forged")]
        }
        var parameters: HanlinObject<HanlinJSONValue> = ["qualityLevel": .string("fast")]
        let original = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applyVisionKitComposer(configuration: settings,
                operationID: "visionkit.scan_data", parameters: &parameters)
        }
        #expect(parameters == original)
    }

    @Test(arguments: ["textLanguages", "barcodeSymbologies", "textContentType"])
    func explicitNativeDefaultClearsModelListsEvenWhenTheUIRemovesEmptyText(_ field: String) throws {
        var parameters: HanlinObject<HanlinJSONValue> = [
            "textLanguages": .array([.string("he")]), "barcodeSymbologies": .array([.string("QR")]),
            "textContentType": .string("emailAddress")
        ]
        let original = parameters
        let modeKey = field == "textContentType" ? field : field + "Mode"
        // This is the original configuration view's emitted shape after clearing
        // optional text: the text key is absent; the explicit choice remains.
        try AppleNativeTool.applyVisionKitComposer(configuration: [modeKey: .string("native")],
            operationID: "visionkit.scan_data", parameters: &parameters)
        #expect(parameters[field] == nil)
        for (key, value) in original where key != field { #expect(parameters[key] == value) }
        guard case .data(let request) = try AppleNativeTool.visionKitRequest(
            operationID: "visionkit.scan_data", parameters: parameters) else {
            Issue.record("Expected original live request"); return
        }
        if field == "textLanguages" { #expect(request.textLanguages == nil) }
        else if field == "barcodeSymbologies" { #expect(request.barcodeSymbologies == nil) }
        else { #expect(request.textContentType == nil) }
    }

    @Test(arguments: ["textLanguages", "barcodeSymbologies"])
    func explicitListRequiresTheVisibleValueAndCannotSilentlyClearIt(_ field: String) {
        var parameters: HanlinObject<HanlinJSONValue> = [field: .array([.string(field == "textLanguages" ? "he" : "QR")])]
        let original = parameters
        #expect(throws: (any Error).self) {
            try AppleNativeTool.applyVisionKitComposer(configuration: [field + "Mode": .string("replace")],
                operationID: "visionkit.scan_data", parameters: &parameters)
        }
        #expect(parameters == original)
    }

    @Test func passiveCapabilityReadNeverInheritsScanControls() throws {
        var parameters: HanlinObject<HanlinJSONValue> = [:]
        try AppleNativeTool.applyVisionKitComposer(configuration: ["output": .string("pdf"), "dataTypes": .string("both")],
            operationID: "visionkit.capabilities", parameters: &parameters)
        #expect(parameters.isEmpty)
    }

    @Test(arguments: ["visionkit.scan_document", "visionkit.scan_data"])
    func genericHostCannotProvideANativePresenter(_ operationID: String) async {
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: operationID,
                parametersJSON: "{}", context: .forAgent())
            Issue.record("A JSON call cannot present or start a native scanner.")
        } catch let HanlinHostServiceError.invalidCallerContext(reason) {
            #expect(reason == "Scanning requires the original visible NativeApp continuation.")
        } catch { Issue.record("Unexpected original Host failure: \(error)") }
    }

    @Test func installedCatalogExposesScansOnlyAsAgentContinuations() async throws {
        let json = try await HanlinSystemServicesBroker().invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"visionkit"}"#, context: .forAgent())
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(entries.count == 3)
        for entry in entries {
            #expect(entry.toolIDs == ["apple_visionkit"] && entry.exposure["agent"] == "exposed")
            if entry.operationID != "visionkit.capabilities" {
                for consumer in ["expo", "nativescript", "agentFreeCode", "node", "typescript", "python", "jsc"] {
                    #expect(entry.exposure[consumer] == "notExposed")
                }
            }
            #expect(entry.verification["device"] == "NOT_RUN")
        }
    }
}
#endif
