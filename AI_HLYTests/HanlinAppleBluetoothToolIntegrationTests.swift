import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

@Suite("Bluetooth original Tool continuation and Host admission", .serialized)
@MainActor
struct HanlinAppleBluetoothToolIntegrationTests {
    private static let peripheral = "08f0b381-530b-4dc3-b628-c8ce66b3d8d4"

    private func context() -> NativeToolExecutionContext {
        .init(localeIdentifier: "he", chatID: UUID().uuidString, requestID: UUID().uuidString,
            attachmentResolver: { _ in
                Issue.record("Bluetooth must not resolve files or borrow attachment authority.")
                return Data()
            })
    }

    private func request(_ operation: HanlinAppleBluetoothOperation) -> HanlinAppleBluetoothRequest {
        switch operation {
        case .capabilities:
            return .init(operation: operation)
        case .requestAuthorization:
            return .init(operation: operation, timeoutSeconds: 0.125)
        case .scan:
            return .init(operation: operation, timeoutSeconds: 0.125,
                serviceUUIDs: ["180F", "0000180A"], maximumResults: 2)
        case .discover:
            return .init(operation: operation, timeoutSeconds: 0.125,
                peripheralID: Self.peripheral, serviceUUIDs: ["180F"])
        case .readCharacteristic:
            return .init(operation: operation, timeoutSeconds: 0.125,
                peripheralID: Self.peripheral, serviceUUID: "180F", characteristicUUID: "2A19")
        case .writeCharacteristic:
            return .init(operation: operation, timeoutSeconds: 0.125,
                peripheralID: Self.peripheral, serviceUUID: "180F", characteristicUUID: "2A19",
                valueBase64: Data([0, 1, 255, 128]).base64EncodedString())
        case .observeCharacteristic:
            return .init(operation: operation, timeoutSeconds: 0.125,
                peripheralID: Self.peripheral, serviceUUID: "180F", characteristicUUID: "2A19",
                maximumValues: 2)
        }
    }

    private func parameters(_ request: HanlinAppleBluetoothRequest) throws -> HanlinObject<HanlinJSONValue> {
        let json = try request.encodedJSON()
        guard case let .object(value) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded) else {
            throw HanlinAppleBluetoothError.invalidRequest("test_fixture_object")
        }
        return value
    }

    private func arguments(_ request: HanlinAppleBluetoothRequest) throws -> String {
        var values = try parameters(request)
        values["operation"] = nil
        return String(decoding: try HanlinJSONValue.object([
            "operationID": .string(request.operation.operationID), "parameters": .object(values)
        ]).canonicalJSONData(limits: .unbounded), as: UTF8.self)
    }

    private func requireOriginalCatalog() throws {
        for operation in HanlinAppleBluetoothOperation.allCases {
            _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
                "The original owner must compose the real Bluetooth catalog before this App gate. Do not inject test descriptors.")
        }
    }

    private func presentationClaim(_ canPresentUI: Bool) -> HanlinHostCallContext {
        let original = HanlinHostCallContext.forAgent()
        return .init(subject: original.subject, origin: original.origin,
            appID: original.appID, installedPackageID: original.installedPackageID,
            appSessionID: original.appSessionID, runtimeSessionID: original.runtimeSessionID,
            effectiveCapabilities: original.effectiveCapabilities, storageScope: original.storageScope,
            runtimeWorkspaceIdentifier: original.runtimeWorkspaceIdentifier,
            userGesturePresent: false, canPresentUI: canPresentUI)
    }

    @Test(arguments: HanlinAppleBluetoothOperation.allCases)
    func sharedDecoderPreservesEveryOriginalTypedRequest(_ operation: HanlinAppleBluetoothOperation) throws {
        let native = request(operation)
        var values = try parameters(native)
        let exact = try AppleNativeTool.bluetoothRequest(operationID: operation.operationID, parameters: values)
        #expect(exact == native)
        values["operation"] = nil
        let injected = try AppleNativeTool.bluetoothRequest(operationID: operation.operationID, parameters: values)
        let hostJSON = String(decoding: try HanlinJSONValue.object(values).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let host = try HanlinSystemServicesBroker.bluetoothRequest(
            operationID: operation.operationID, parametersJSON: hostJSON, inputCount: 0)
        #expect(injected == native && host == native)
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.requestAuthorization, .scan, .discover,
        .readCharacteristic, .writeCharacteristic, .observeCharacteristic])
    func originalToolOffersOnlyTheUnexecutedNativeRoute(_ operation: HanlinAppleBluetoothOperation) async throws {
        try requireOriginalCatalog()
        let native = request(operation)
        #if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
        let result = await AppleNativeTool(kind: .bluetooth).execute(
            argumentsJSON: try arguments(native), context: context())
        #expect(result.outcome == .rejectedByAvailability)
        guard case let .object(receipt) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(result.modelText.utf8), limits: .unbounded) else {
            Issue.record("Expected a structured no-effect continuation receipt."); return
        }
        #expect(receipt["status"] == .string("requiresInteractiveSession"))
        #expect(receipt["operationID"] == .string(operation.operationID))
        for key in ["operationExecuted", "managerCreated", "scanStarted", "writeSubmitted", "automaticRetryAllowed"] {
            #expect(receipt[key] == .bool(false))
        }
        #expect(receipt["requiresExplicitAction"] == .bool(true))
        #expect(receipt["continuationScope"] == .string("nativeApplicationSession"))
        let actions = result.uiBlocks.flatMap(\.actions)
        #expect(actions.count == 1 && !actions.contains { $0.type == .openURL })
        let action = try #require(actions.first)
        #expect(action.type == .openAppRoute)
        let route = try #require(action.route)
        #expect(route.appID == HanlinAppleBluetoothRoute.appID && route.screen == HanlinAppleBluetoothRoute.screen)
        #expect(Set(route.payload.values.keys) == ["requestJSON"])
        let decoded = try HanlinAppleBluetoothRoute.request(from: route)
        #expect(decoded == native)
        #else
        do {
            _ = try AppleNativeTool.bluetoothSessionRequired(native)
            Issue.record("A native service without the original NativeApp must not offer its route.")
        } catch let error as HanlinAppleBluetoothError {
            #expect(error == .unsupportedPlatform)
        }
        #endif
    }

    @Test(arguments: [
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"]},"inputAttachments":["file"]}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"]},"audioAttachment":"file"}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"operation":"discover"}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"canPresentUI":true}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"userGesturePresent":true}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"appSessionID":"borrowed"}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"nativeContext":{}}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"filePath":"/tmp/value"}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"timeoutSeconds":null}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"maximumResults":0}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"timeoutSeconds":61}}"#,
        #"{"operationID":"bluetooth.pair","parameters":{}}"#,
        #"{"operationID":"Bluetooth.scan","parameters":{"serviceUUIDs":["180F"]}}"#,
        #"{"operationID":"bluetooth.scan","parameters":[]}"#,
        #"{"operationID":"bluetooth.scan","parameters":null}"#,
        #"{"operationID":"bluetooth.scan","operationID":"bluetooth.capabilities","parameters":{}}"#,
        #"{"operationID":"bluetooth.scan","parameters":{"serviceUUIDs":["180F"],"serviceUUIDs":["180A"]}}"#
    ])
    func invalidEnvelopeOrAuthorityNeverProducesNavigation(_ json: String) async throws {
        try requireOriginalCatalog()
        let result = await AppleNativeTool(kind: .bluetooth).execute(argumentsJSON: json, context: context())
        #expect(result.isError)
        #expect(!result.uiBlocks.flatMap(\.actions).contains { $0.type == .openAppRoute || $0.type == .openURL })
    }

    @Test(arguments: [
        #"{"operation":"scan"}"#,
        #"{"operation":"scan","serviceUUIDs":[]}"#,
        #"{"operation":"discover","peripheralID":"08f0b381-530b-4dc3-b628-c8ce66b3d8d4"}"#,
        #"{"operation":"discover","peripheralID":"08f0b381-530b-4dc3-b628-c8ce66b3d8d4","serviceUUIDs":[]}"#
    ])
    func bindingPreservesExplicitNativeServiceFilters(_ json: String) throws {
        guard case let .object(values) = try HanlinJSONValue.decodeCanonicalJSON(Data(json.utf8), limits: .unbounded),
              case let .string(raw)? = values["operation"] else {
            Issue.record("Invalid test fixture."); return
        }
        do {
            _ = try AppleNativeTool.bluetoothRequest(operationID: "bluetooth." + raw, parameters: values)
            Issue.record("An unfiltered scan or discovery must not become an interactive request.")
        } catch let error as HanlinAppleBluetoothError {
            switch error {
            case .invalidRequest: break
            default: Issue.record("Unexpected native rejection: \(error)")
            }
        }
    }

    @Test(arguments: [
        #"{"operation":"request_authorization","canPresentUI":true}"#,
        #"{"operation":"request_authorization","operationID":"bluetooth.scan"}"#,
        #"{"operation":"request_authorization","timeoutSeconds":null}"#,
        #"{"operation":"scan","serviceUUIDs":["180F"]}"#,
        #"{"operation":"request_authorization","operation":"scan"}"#
    ])
    func originalHostDecoderRejectsConflictingOrAdditionalFields(_ json: String) throws {
        do {
            _ = try HanlinSystemServicesBroker.bluetoothRequest(
                operationID: "bluetooth.request_authorization", parametersJSON: json, inputCount: 0)
            Issue.record("Invalid or conflicting input must not be converted into native authority.")
        } catch {}
    }

    @Test(arguments: [1, 2])
    func decoderDoesNotAcceptFileInputs(_ inputCount: Int) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.bluetoothRequest(
                operationID: "bluetooth.capabilities", parametersJSON: "{}", inputCount: inputCount)
        }
    }

    @Test func multibyteOuterWireOverflowPrecedesMalformedJSONParsing() async {
        let limit = max(HanlinAppleBluetoothBudget.standard.maximumWireBytes,
            HanlinAppleAccessorySetupBudget.standard.maximumWireBytes) + 4_096
        let input = String(repeating: "א", count: limit / 2 + 1)
        #expect(input.count < limit && input.utf8.count > limit)
        let result = await AppleNativeTool(kind: .bluetooth).execute(argumentsJSON: input, context: context())
        #expect(result.isError && result.uiBlocks.flatMap(\.actions).isEmpty)
        #expect(result.modelText.contains("The Bluetooth tool request exceeds its combined native wire limit."))
    }

    @Test func hostWireAdmissionUsesTheOriginalByteBudgetBeforeJSON() {
        let limit = HanlinAppleBluetoothBudget.standard.maximumWireBytes
        let input = String(repeating: "א", count: limit / 2 + 1)
        #expect(throws: HanlinAppleBluetoothError.invalidRequest("wire_byte_budget")) {
            try HanlinSystemServicesBroker.bluetoothRequest(
                operationID: "bluetooth.capabilities", parametersJSON: input, inputCount: 0)
        }
    }

    @Test func changingInputCannotMutateASealedWriteContinuation() throws {
        #if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
        let original = request(.writeCharacteristic)
        var values = try parameters(original)
        let sealed = try AppleNativeTool.bluetoothRequest(operationID: original.operation.operationID, parameters: values)
        let result = try AppleNativeTool.bluetoothSessionRequired(sealed)
        values["valueBase64"] = .string(Data([9, 8, 7]).base64EncodedString())
        values["peripheralID"] = .string("a85611ac-7d32-4fd6-a66d-44f59bba883e")
        let route = try #require(result.uiBlocks.flatMap(\.actions).first?.route)
        let restored = try HanlinAppleBluetoothRoute.request(from: route)
        #expect(restored == original && sealed == original)
        let currentInput = try AppleNativeTool.bluetoothRequest(operationID: original.operation.operationID, parameters: values)
        #expect(currentInput != restored)
        #else
        let original = request(.writeCharacteristic)
        #expect(throws: HanlinAppleBluetoothError.unsupportedPlatform) {
            try AppleNativeTool.bluetoothSessionRequired(original)
        }
        #endif
    }

    @Test func cancellationBeforeContinuationCreatesNoAction() async {
        let native = request(.scan)
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try AppleNativeTool.bluetoothSessionRequired(native)
                Issue.record("Cancelled work must not create an Open action."); return false
            } catch is CancellationError {
                return true
            } catch {
                Issue.record("Expected cancellation, received \(error)."); return false
            }
        }
        let cancelled = await task.value
        #expect(cancelled)
    }

    @Test(arguments: HanlinAppleBluetoothAuthorization.allCases)
    func passiveCardPreservesEachNativeAuthorizationWithoutRadioClaims(
        _ authorization: HanlinAppleBluetoothAuthorization) throws {
        let native = HanlinAppleBluetoothCapabilities(frameworkAvailable: true,
            authorization: authorization, nativeAuthorizationRawValue: 23, usageDescriptionPresent: true)
        let json = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(native), as: UTF8.self)
        let blocks = try AppleNativeTool.bluetoothResultBlocks(json: json)
        let rows = blocks.flatMap(\.keyValues)
        #expect(blocks.flatMap(\.actions).isEmpty)
        #expect(rows.first { $0.id == "authorization" }?.value ==
            RuntimeL10n.appleNative("bluetoothNative.authorization." + authorization.rawValue))
        for key in ["managerCreated", "hardwareStateObserved"] {
            #expect(rows.first { $0.id == key }?.value == RuntimeL10n.appleNative("bluetoothNative.no"))
        }
        #expect(rows.first { $0.id == "requiresExplicitAuthorizationRequest" }?.value ==
            RuntimeL10n.appleNative("bluetoothNative.yes"))
        #expect(rows.first { $0.id == "nativeAuthorizationRawValue" }?.value == "23")
        #expect(!rows.contains { ["poweredOn", "connected", "paired", "writeSubmitted"].contains($0.id) })
    }

    @Test(arguments: [false, true])
    func absentOrUnknownNativeCodeAndMissingConfigurationArePreserved(_ hasCode: Bool) throws {
        let native = HanlinAppleBluetoothCapabilities(frameworkAvailable: false,
            authorization: .unknown, nativeAuthorizationRawValue: hasCode ? -77 : nil, usageDescriptionPresent: false)
        let json = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(native), as: UTF8.self)
        let blocks = try AppleNativeTool.bluetoothResultBlocks(json: json)
        let rows = blocks.flatMap(\.keyValues)
        #expect(rows.first { $0.id == "frameworkAvailable" }?.value == RuntimeL10n.appleNative("bluetoothNative.unavailable"))
        #expect(rows.first { $0.id == "usageDescriptionPresent" }?.value == RuntimeL10n.appleNative("bluetoothNative.no"))
        #expect(rows.first { $0.id == "nativeAuthorizationRawValue" }?.value == (hasCode ? "-77" : nil))
        #expect(blocks.flatMap(\.actions).isEmpty)
    }

    @Test func passiveCapabilitiesCannotBecomeAnInteractiveContinuation() {
        #expect(throws: HanlinAppleBluetoothError.invalidRequest("capabilities_has_no_interactive_continuation")) {
            try AppleNativeTool.bluetoothSessionRequired(.init(operation: .capabilities))
        }
    }

    @Test func canonicalToolSchemaUsesOriginalOperationsWithoutResourceOrAuthority() throws {
        try requireOriginalCatalog()
        let tool = AppleNativeTool(kind: .bluetooth)
        let schema = tool.openAIToolSchema()
        let function = try #require(schema["function"] as? [String: Any])
        #expect(function["name"] as? String == "apple_bluetooth")
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operationID", "parameters"])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        // Preserve exact original Bluetooth admission while the same Tool
        // also advertises the globally registered AccessorySetupKit family.
        let bluetoothIDs = ids.filter { $0.hasPrefix("bluetooth.") }
        #if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
        #expect(Set(bluetoothIDs) == Set(HanlinAppleBluetoothOperation.allCases.map(\.operationID)))
        #else
        #expect(Set(bluetoothIDs) == ["bluetooth.capabilities"])
        #endif
        let setupIDs: Set<String>
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
        setupIDs = Set(HanlinAppleAccessorySetupOperation.allCases.map(\.operationID))
        #else
        setupIDs = ["accessory_setup.capabilities"]
        #endif
        #expect(Set(ids) == Set(bluetoothIDs).union(setupIDs))
        #expect(ids.count == Set(ids).count)
        let native = try #require(properties["parameters"] as? [String: Any])
        let fields = try #require(native["properties"] as? [String: Any])
        for key in ["canPresentUI", "userGesturePresent", "appSessionID", "nativeContext", "path", "inputAttachments",
            "configuration", "productImage", "newName", "grant"] {
            #expect(fields[key] == nil)
        }
        #expect(tool.catalogEntry.composerConfiguration == nil)
    }

    @Test(arguments: [HanlinAppleBluetoothOperation.requestAuthorization, .scan, .discover,
        .readCharacteristic, .writeCharacteristic, .observeCharacteristic], [false, true])
    func genericJSONHostCannotReplaceTheLiveNativeContext(
        _ operation: HanlinAppleBluetoothOperation, _ canPresentUI: Bool) async throws {
        try requireOriginalCatalog()
        let native = request(operation)
        do {
            _ = try await HanlinSystemServicesBroker().executeApple(
                operationID: operation.operationID, parametersJSON: native.encodedJSON(),
                context: presentationClaim(canPresentUI))
            Issue.record("A JSON call, including a true canPresentUI claim, must never create a Bluetooth manager.")
        } catch let HanlinHostServiceError.invalidCallerContext(reason) {
            #expect(!reason.isEmpty)
        } catch {
            Issue.record("Unexpected original Host admission failure: \(error)")
        }
    }

    @Test func passiveGenericHostUsesActualFactsWithoutUIOrRadio() async throws {
        try requireOriginalCatalog()
        let owner = HanlinHostCallContext.forAgent()
        #expect(!owner.canPresentUI && !owner.userGesturePresent)
        let json = try await HanlinSystemServicesBroker().executeApple(
            operationID: "bluetooth.capabilities", parametersJSON: "{}", context: owner)
        let native = try JSONDecoder().decode(HanlinAppleBluetoothCapabilities.self, from: Data(json.utf8))
        #expect(native == HanlinAppleBluetoothService.capabilities())
        #expect(!native.managerCreated && !native.hardwareStateObserved)
    }
}
