#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

@Suite("NFC original Tool continuation and Host admission", .serialized)
@MainActor
struct HanlinAppleNFCToolIntegrationTests {
    private static let message = HanlinAppleNFCMessage(records: [
        .init(typeNameFormat: 5, typeBase64: "", identifierBase64: "AP8=", payloadBase64: "AAH/gA==")
    ])

    private func context() -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            attachmentResolver: { _ in
                Issue.record("NFC must never resolve an attachment or borrow file authority.")
                return Data()
            })
    }

    private func requireOriginalCatalog() throws {
        for operation in HanlinAppleNFCOperation.allCases {
            _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
                "Run after the original owner has composed the actual NFC catalog; never inject test descriptors.")
        }
    }

    private func arguments(_ request: HanlinAppleNFCRequest) throws -> String {
        let parameters = try HanlinJSONValue.decodeCanonicalJSON(Data(request.encodedJSON().utf8), limits: .unbounded)
        return String(decoding: try HanlinJSONValue.object([
            "operationID": .string(request.operation.operationID), "parameters": parameters
        ]).canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    @Test(arguments: [HanlinAppleNFCOperation.readNDEF, .writeNDEF])
    func interactiveToolReturnsOnlyTheOriginalImmutableRoute(_ operation: HanlinAppleNFCOperation) async throws {
        try requireOriginalCatalog()
        let request = HanlinAppleNFCRequest(operation: operation, timeoutSeconds: 0.125,
            alertMessage: "סריקה מפורשת", message: operation == .writeNDEF ? Self.message : nil)
        let result = await AppleNativeTool(kind: .nfc).execute(argumentsJSON: try arguments(request), context: context())
        #expect(result.outcome == .rejectedByAvailability)
        guard case let .object(receipt) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(result.modelText.utf8), limits: .unbounded) else {
            Issue.record("Expected the original structured continuation receipt."); return
        }
        #expect(receipt["operationExecuted"] == .bool(false) && receipt["sessionBegan"] == .bool(false))
        #expect(receipt["writeSubmitted"] == .bool(false) && receipt["automaticRetryAllowed"] == .bool(false))
        #expect(receipt["requiresExplicitAction"] == .bool(true))
        #expect(receipt["continuationScope"] == .string("nativeApplicationSession"))
        let actions = result.uiBlocks.flatMap(\.actions)
        #expect(actions.count == 1 && !actions.contains { $0.type == .openURL })
        let action = try #require(actions.first)
        #expect(action.type == .openAppRoute)
        let route = try #require(action.route)
        #expect(route.appID == HanlinAppleNFCRoute.appID && route.screen == HanlinAppleNFCRoute.screen)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        #expect(try HanlinAppleNFCRoute.request(from: route) == request)
    }

    @Test(arguments: [
        #"{"operationID":"nfc.read_ndef","inputAttachments":["file"],"parameters":{}}"#,
        #"{"operationID":"nfc.read_ndef","audioAttachment":"file","parameters":{}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"operation":"write_ndef"}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"canPresentUI":true}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"userGesturePresent":true}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"appSessionID":"borrowed"}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"filePath":"/tmp/tag"}}"#,
        #"{"operationID":"nfc.write_ndef","parameters":{"message":{"records":[]}}}"#,
        #"{"operationID":"nfc.read_ndef","parameters":{"timeoutSeconds":null}}"#,
        #"{"operationID":"nfc.write_lock","parameters":{}}"#,
        #"{"operationID":"NFC.read_ndef","parameters":{}}"#
    ])
    func invalidDataAndSerializedAuthorityNeverReturnNavigation(_ json: String) async throws {
        try requireOriginalCatalog()
        let result = await AppleNativeTool(kind: .nfc).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute || $0.type == .openURL })
    }

    @Test func multibyteWireOverflowIsRejectedBeforeMalformedJSONParsing() async {
        let limit = HanlinAppleNFCBudget.standard.maximumWireBytes + 4_096
        let input = String(repeating: "א", count: limit / 2 + 1)
        #expect(input.count < limit && input.utf8.count > limit)
        let result = await AppleNativeTool(kind: .nfc).execute(argumentsJSON: input, context: context())
        #expect(result.isError && result.uiBlocks.flatMap(\.actions).isEmpty)
        #expect(result.modelText.contains("NFC request exceeds its original wire limit"))
    }

    @Test func toolBindingReusesTheExactHostDecoderAndNativeBinaryFields() throws {
        let request = HanlinAppleNFCRequest(operation: .writeNDEF, timeoutSeconds: 1.5,
            alertMessage: "שלום", message: Self.message)
        let json = try request.encodedJSON()
        guard case let .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            Issue.record("Expected the original native request object."); return
        }
        let tool = try AppleNativeTool.nfcRequest(operationID: request.operation.operationID, parameters: parameters)
        let host = try HanlinSystemServicesBroker.nfcRequest(operationID: request.operation.operationID,
            parametersJSON: json, inputCount: 0)
        #expect(tool == host && host == request)
    }

    @Test(arguments: [false, true])
    func passiveFactsHaveNoTagActionAndKeepUnverifiedAppAccess(_ available: Bool) throws {
        let native = HanlinAppleNFCCapabilities(platformSupported: true,
            readingAvailable: available, usageDescriptionPresent: true)
        let json = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(native), as: UTF8.self)
        let blocks = try AppleNativeTool.nfcResultBlocks(json: json)
        let rows = blocks.flatMap(\.keyValues)
        #expect(rows.count == 6 && blocks.flatMap(\.actions).isEmpty)
        #expect(rows.first { $0.id == "readingAvailable" }?.value ==
            RuntimeL10n.appleNative(available ? "nfcNative.yes" : "nfcNative.no"))
        #expect(rows.first { $0.id == "entitlementVerified" }?.value ==
            RuntimeL10n.appleNative("nfcTool.notVerified"))
        #expect(rows.first { $0.id == "requiresVisibleUserPresentation" }?.value ==
            RuntimeL10n.appleNative("nfcNative.yes"))
    }

    @Test func schemaUsesOriginalOperationsAndExposesNoAttachmentOrAuthority() throws {
        try requireOriginalCatalog()
        let schema = AppleNativeTool(kind: .nfc).openAIToolSchema()
        let function = try #require(schema["function"] as? [String: Any])
        #expect(function["name"] as? String == "apple_nfc")
        let root = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(root["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operationID", "parameters"])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(Set(ids) == Set(HanlinAppleNFCOperation.allCases.map(\.operationID)))
        let parameters = try #require(properties["parameters"] as? [String: Any])
        let fields = try #require(parameters["properties"] as? [String: Any])
        for name in ["canPresentUI", "userGesturePresent", "appSessionID", "path", "inputAttachments", "writeLock"] {
            #expect(fields[name] == nil)
        }
        #expect(AppleNativeTool(kind: .nfc).catalogEntry.composerConfiguration == nil)
    }

    @Test(arguments: [HanlinAppleNFCOperation.readNDEF, .writeNDEF])
    func genericHostRequiresTheOriginalVisibleTypedContinuation(_ operation: HanlinAppleNFCOperation) async throws {
        try requireOriginalCatalog()
        let request = HanlinAppleNFCRequest(operation: operation,
            message: operation == .writeNDEF ? Self.message : nil)
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(operationID: operation.operationID,
                parametersJSON: request.encodedJSON(), context: .forAgent())
            Issue.record("Generic JSON Host must not construct an NFC reader.")
        } catch let HanlinHostServiceError.invalidCallerContext(reason) {
            #expect(reason == "NFC scanning requires the original visible NativeApp continuation.")
        } catch { Issue.record("Unexpected original Host admission failure: \(error)") }
    }

    @Test func passiveGenericHostMatchesNativeFactsWithoutUIAuthority() async throws {
        try requireOriginalCatalog()
        let owner = HanlinHostCallContext.forAgent()
        #expect(!owner.canPresentUI)
        let json = try await HanlinSystemServicesBroker().executeApple(
            operationID: "nfc.capabilities", parametersJSON: "{}", context: owner)
        let result = try JSONDecoder().decode(HanlinAppleNFCCapabilities.self, from: Data(json.utf8))
        #expect(result == HanlinAppleNFCService.capabilities() && !result.entitlementVerified)
    }
}
#endif
