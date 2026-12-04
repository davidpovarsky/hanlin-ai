#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit)
import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Real original request/route/Tool and DTO presentation boundaries. No native
/// session, picker or hardware action is executed. Positive Tool tests require
/// original global membership, never a fixture descriptor registry.
@MainActor
@Suite("Accessory setup original Tool boundaries", .serialized)
struct HanlinAppleAccessorySetupToolIntegrationTests {
    private func context() -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            attachmentResolver: { _ in
                Issue.record("Accessory setup must not resolve a file or borrow attachment authority.")
                return Data()
            })
    }

    private func request(_ operation: HanlinAppleAccessorySetupOperation) -> HanlinAppleAccessorySetupRequest {
        switch operation {
        case .capabilities: .init(operation: operation)
        case .accessories: .init(operation: operation, timeoutSeconds: 10)
        case .showPicker: .init(operation: operation, profileIDs: ["fixture.profile"], timeoutSeconds: 10)
        case .renameAccessory, .removeAccessory:
            .init(operation: operation, accessoryID: "08f0b381-530b-4dc3-b628-c8ce66b3d8d4", timeoutSeconds: 10)
        }
    }

    private func parameters(_ request: HanlinAppleAccessorySetupRequest) throws -> HanlinObject<HanlinJSONValue> {
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(request.encodedJSON().utf8), limits: .unbounded) else {
            throw HanlinAppleAccessorySetupError.invalidRequest("test_fixture_object")
        }
        return value
    }

    private func arguments(_ request: HanlinAppleAccessorySetupRequest) throws -> String {
        var values = try parameters(request)
        values["operation"] = nil
        return String(decoding: try HanlinJSONValue.object([
            "operationID": .string(request.operation.operationID), "parameters": .object(values)
        ]).canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    private func requireOriginalCatalog() throws {
        for operation in HanlinAppleAccessorySetupOperation.allCases {
            _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
                "Original global AccessorySetupKit registration is required; do not inject test descriptors.")
        }
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases)
    func sharedDecoderPreservesTheOriginalNativeRequest(_ operation: HanlinAppleAccessorySetupOperation) throws {
        let original = request(operation)
        var values = try parameters(original)
        let explicit = try AppleNativeTool.accessorySetupRequest(operationID: operation.operationID, parameters: values)
        #expect(explicit == original)
        values["operation"] = nil
        let inferred = try AppleNativeTool.accessorySetupRequest(operationID: operation.operationID, parameters: values)
        let hostJSON = String(decoding: try HanlinJSONValue.object(values).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let host = try HanlinSystemServicesBroker.accessorySetupRequest(
            operationID: operation.operationID, parametersJSON: hostJSON, inputCount: 0)
        #expect(inferred == original && host == original)
    }

    @Test(arguments: [
        #"{"operation":"accessories","profileIDs":["fixture.profile"]}"#,
        #"{"profileIDs":["fixture.profile"],"grant":true}"#,
        #"{"profileIDs":["fixture.profile"],"configuration":{}}"#,
        #"{"profileIDs":["fixture.profile"],"productImage":"not-an-image"}"#,
        #"{"profileIDs":["fixture.profile"],"bluetoothServiceUUID":"180D"}"#,
        #"{"profileIDs":["fixture.profile"],"newName":"injected"}"#,
        #"{"profileIDs":["fixture.profile"],"nativeContext":{}}"#,
        #"{"profileIDs":["fixture.profile"],"timeoutSeconds":null}"#,
        #"{"profileIDs":["fixture.profile"],"profileIDs":["other"]}"#,
        #"{"operation":"show_picker","operation":"accessories","profileIDs":["fixture.profile"]}"#
    ])
    func hostBindingRejectsConflictingFieldsAndDataAsAuthority(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.accessorySetupRequest(
                operationID: "accessory_setup.show_picker", parametersJSON: json, inputCount: 0)
        }
    }

    @Test(arguments: ["accessory_setup.unknown", "bluetooth.scan", "Accessory_Setup.show_picker"])
    func foreignOrUnknownOperationIDsCannotBorrowTheBinding(_ operationID: String) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.accessorySetupRequest(
                operationID: operationID, parametersJSON: #"{"profileIDs":["fixture.profile"]}"#, inputCount: 0)
        }
    }

    @Test(arguments: [-1, 1, 2])
    func resourceInputsCannotSupplySetupAuthority(_ inputCount: Int) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.accessorySetupRequest(
                operationID: "accessory_setup.capabilities", parametersJSON: "{}", inputCount: inputCount)
        }
    }

    @Test
    func hostWireAdmissionPrecedesMalformedJSONAndCountsBytes() {
        let limit = HanlinAppleAccessorySetupBudget.standard.maximumWireBytes
        let json = String(repeating: "א", count: limit / 2 + 1)
        #expect(json.count < limit && json.utf8.count > limit)
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("request_wire_bytes")) {
            try HanlinSystemServicesBroker.accessorySetupRequest(
                operationID: "accessory_setup.capabilities", parametersJSON: json, inputCount: 0)
        }
    }

    @Test
    func onlyTheTrustedSwiftPolicyCanRaiseWorkAdmission() throws {
        let policy = HanlinAppleAccessorySetupBudget(maximumProfiles: 300, maximumTimeoutSeconds: 900)
        let original = HanlinAppleAccessorySetupRequest(operation: .showPicker,
            profileIDs: (0..<257).map { "fixture.\($0)" }, timeoutSeconds: 600)
        let json = try original.encodedJSON(budget: policy)
        let admitted = try HanlinSystemServicesBroker.accessorySetupRequest(
            operationID: original.operation.operationID, parametersJSON: json, inputCount: 0, budget: policy)
        #expect(admitted == original)
        #expect(throws: HanlinAppleAccessorySetupError.self) {
            try HanlinSystemServicesBroker.accessorySetupRequest(
                operationID: original.operation.operationID, parametersJSON: json, inputCount: 0)
        }
        #expect(throws: HanlinAppleAccessorySetupError.self) {
            try HanlinSystemServicesBroker.accessorySetupRequest(operationID: "accessory_setup.show_picker",
                parametersJSON: #"{"profileIDs":["fixture.profile"],"maximumProfiles":300}"#, inputCount: 0)
        }
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases.filter { $0 != .capabilities })
    func wholeToolOffersOnlyAnUnexecutedOriginalRoute(_ operation: HanlinAppleAccessorySetupOperation) async throws {
        try requireOriginalCatalog()
        let original = request(operation)
        let result = await AppleNativeTool(kind: .bluetooth).execute(
            argumentsJSON: try arguments(original), context: context())
        #expect(result.outcome == .rejectedByAvailability)
        guard case let .object(receipt) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(result.modelText.utf8), limits: .unbounded) else {
            Issue.record("Expected an original no-effect continuation receipt."); return
        }
        #expect(receipt["operationID"] == .string(operation.operationID))
        #expect(receipt["status"] == .string("requiresInteractiveSession"))
        for key in ["operationExecuted", "sessionCreated", "actionSubmitted", "automaticRetryAllowed"] {
            #expect(receipt[key] == .bool(false))
        }
        #expect(receipt["requiresExplicitAction"] == .bool(true))
        let actions = result.uiBlocks.flatMap(\.actions)
        #expect(actions.count == 1 && actions.allSatisfy { $0.type == .openAppRoute })
        let route = try #require(actions.first?.route)
        #expect(route.appID == HanlinAppleBluetoothRoute.appID)
        #expect(route.screen == HanlinAppleBluetoothRoute.accessorySetupScreen)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        let restored = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        #expect(restored == original)
    }

    @Test(arguments: [
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"]},"inputAttachments":["file"]}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"]},"audioAttachment":"file"}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"]},"canPresentUI":true}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":null}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":[]}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"],"nativeContext":{}}}"#,
        #"{"operationID":"accessory_setup.rename_accessory","parameters":{"accessoryID":"08f0b381-530b-4dc3-b628-c8ce66b3d8d4","newName":"injected"}}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"],"operation":"accessories"}}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":[false]}}"#,
        #"{"operationID":"accessory_setup.show_picker","operationID":"accessory_setup.capabilities","parameters":{}}"#,
        #"{"operationID":"accessory_setup.show_picker","parameters":{"profileIDs":["fixture.profile"],"profileIDs":["other"]}}"#,
        #"{"operationID":"accessory_setup.pair","parameters":{}}"#
    ])
    func invalidEnvelopeCannotProduceAnInteractiveAction(_ json: String) async throws {
        try requireOriginalCatalog()
        let result = await AppleNativeTool(kind: .bluetooth).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute || $0.type == .openURL })
    }

    @Test
    func mixedEnvelopeAdmitsALegalAccessoryRequestAboveTheOldBluetoothCeiling() async throws {
        try requireOriginalCatalog()
        let ids = (0..<5).map { String(repeating: "a", count: 59_998) + ".\($0)" }
        let original = HanlinAppleAccessorySetupRequest(operation: .showPicker, profileIDs: ids)
        try original.validate()
        let json = try arguments(original)
        #expect(json.utf8.count > HanlinAppleBluetoothBudget.standard.maximumWireBytes + 4_096)
        #expect(json.utf8.count < HanlinAppleAccessorySetupBudget.standard.maximumWireBytes)
        let result = await AppleNativeTool(kind: .bluetooth).execute(argumentsJSON: json, context: context())
        #expect(result.outcome == .rejectedByAvailability)
        let route = try #require(result.uiBlocks.flatMap(\.actions).first?.route)
        let restored = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        #expect(restored == original)
        // These are request IDs only; no configured product or native session is fabricated.
    }

    @Test
    func mixedEnvelopePreservesTheOriginalBluetoothRawEnvelopeCeiling() async throws {
        _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "bluetooth.request_authorization"))
        let oldMaximum = HanlinAppleBluetoothBudget.standard.maximumWireBytes + 4_096
        let json = String(repeating: " ", count: oldMaximum) +
            #"{"operationID":"bluetooth.request_authorization","parameters":{}}"#
        #expect(json.utf8.count < HanlinAppleAccessorySetupBudget.standard.maximumWireBytes)
        let result = await AppleNativeTool(kind: .bluetooth).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(result.modelText.contains("The Bluetooth request exceeds its original wire limit."))
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute })
    }

    @Test
    func cancellationBeforeContinuationCreatesNoAction() async {
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try AppleNativeTool.accessorySetupSessionRequired(
                    .init(operation: .showPicker, profileIDs: ["fixture.profile"]))
                Issue.record("Cancelled work created a continuation."); return false
            } catch is CancellationError { return true }
            catch { Issue.record("Unexpected cancellation error: \(error)"); return false }
        }
        let cancelled = await task.value
        #expect(cancelled)
    }

    @Test
    func editingCallerValuesCannotChangeASealedAccessoryRoute() throws {
        let original = request(.showPicker)
        var values = try parameters(original)
        let sealed = try AppleNativeTool.accessorySetupRequest(
            operationID: original.operation.operationID, parameters: values)
        let result = try AppleNativeTool.accessorySetupSessionRequired(sealed)
        values["profileIDs"] = .array([.string("different.profile")])
        let route = try #require(result.uiBlocks.flatMap(\.actions).first?.route)
        let restored = try HanlinAppleBluetoothRoute.accessorySetupRequest(from: route)
        #expect(restored == original)
        let later = try AppleNativeTool.accessorySetupRequest(
            operationID: original.operation.operationID, parameters: values)
        #expect(later != restored)
    }

    @Test
    func passiveFactsCannotBecomeAnInteractiveContinuation() {
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("capabilities_has_no_interactive_continuation")) {
            try AppleNativeTool.accessorySetupSessionRequired(.init(operation: .capabilities))
        }
    }

    @Test
    func actualPassiveNativeFactsRenderWithoutAnActionOrSessionClaim() throws {
        let native = HanlinAppleBluetoothService.accessorySetupCapabilities()
        let json = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(native), as: UTF8.self)
        let blocks = try AppleNativeTool.accessorySetupResultBlocks(json: json)
        #expect(blocks.flatMap(\.actions).isEmpty && blocks.flatMap(\.items).isEmpty)
        let values = blocks.flatMap(\.keyValues)
        for key in ["configurationProvided", "configurationValid", "nativeSessionCreated", "hardwareSupportObserved"] {
            #expect(values.first { $0.id == key }?.value == RuntimeL10n.appleNative("bluetoothNative.no"))
        }
        #expect(!values.contains { ["paired", "connected", "actionSubmitted"].contains($0.id) })
        #expect(blocks.first?.body == RuntimeL10n.appleNative("accessorySetupTool.unconfigured"))
    }

    @Test
    func escapedNativeFactsMayExceedRequestWireBytesWithoutLosingProfiles() throws {
        // DTO presentation fixture only. This is not an actual configured
        // Bundle, native callback, product image or physical accessory.
        let name = String(repeating: "\"", count: 60_000)
        let profiles = (0..<16).map {
            HanlinAppleAccessorySetupProfileSummary(id: "fixture.\($0)", displayName: name)
        }
        let policy = HanlinAppleAccessorySetupBudget.standard
        #expect(name.utf8.count < policy.maximumTextBytes)
        #expect(profiles.reduce(0) { $0 + $1.id.utf8.count + $1.displayName.utf8.count } < policy.maximumTotalTextBytes)
        let facts = HanlinAppleAccessorySetupCapabilities(platformSupported: true, configurationProvided: true,
            configuredProfileCount: profiles.count, configurationValid: true, configurationIssues: [],
            configuredOperations: HanlinAppleAccessorySetupOperation.allCases, configuredProfiles: profiles)
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(facts)
        #expect(data.count > policy.maximumWireBytes)
        let blocks = try AppleNativeTool.accessorySetupResultBlocks(json: String(decoding: data, as: UTF8.self))
        let rows = blocks.flatMap(\.items)
        #expect(rows.count == profiles.count)
        #expect(rows.map(\.id) == profiles.map(\.id))
        #expect(rows.map(\.title) == profiles.map(\.displayName))
        #expect(rows.allSatisfy { $0.actions.isEmpty && $0.url == nil })
        #expect(blocks.flatMap(\.actions).isEmpty)
        let values = blocks.flatMap(\.keyValues)
        for key in ["nativeSessionCreated", "hardwareSupportObserved"] {
            #expect(values.first { $0.id == key }?.value == RuntimeL10n.appleNative("bluetoothNative.no"))
        }
    }
}
#endif
