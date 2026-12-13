import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(CoreBluetooth)
import CoreBluetooth
#endif
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
import AccessorySetupKit
import UIKit
#endif

@Suite("Original AccessorySetupKit request, configuration and receipt contracts", .serialized)
struct HanlinAppleAccessorySetupTests {
    private static let id = "D32CF0B6-0964-4F83-919E-98740F5C6954"
    private static let instant = Date(timeIntervalSince1970: 1_800_000_000.125)

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases)
    func exactOperationRoundTrips(_ operation: HanlinAppleAccessorySetupOperation) throws {
        let request = Self.request(operation)
        let encoded = try request.encodedJSON()
        let decoded = try HanlinAppleAccessorySetupRequest.decode(encoded)
        #expect(decoded == request)
        #expect(operation.operationID == "accessory_setup." + operation.rawValue)
        let fields = try #require(JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
        #expect(Set(fields.keys).isSubset(of: operation.requestKeys))
    }

    @Test(arguments: ["grant", "configuration", "productImage", "bluetoothServiceUUID", "newName", "sessionID"])
    func wireCannotSupplyAuthorityOrNativeProductIdentity(_ field: String) throws {
        let json = #"{"operation":"show_picker","profileIDs":["test.profile"],""# + field + #"":"anything"}"#
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("operation_or_fields")) {
            try HanlinAppleAccessorySetupRequest.decode(json)
        }
    }

    @Test(arguments: [
        #"{"operation":"capabilities","timeoutSeconds":1}"#,
        #"{"operation":"accessories","profileIDs":["test.profile"]}"#,
        #"{"operation":"show_picker","accessoryID":"D32CF0B6-0964-4F83-919E-98740F5C6954","profileIDs":["test.profile"]}"#,
        #"{"operation":"rename_accessory","profileIDs":["test.profile"]}"#,
        #"{"operation":"remove_accessory","accessoryID":null}"#
    ])
    func operationSpecificFieldsAndNullAreRejected(_ json: String) throws {
        #expect(throws: HanlinAppleAccessorySetupError.self) { try HanlinAppleAccessorySetupRequest.decode(json) }
    }

    @Test(arguments: [
        #"{"operation":"show_picker","profileIDs":[]}"#,
        #"{"operation":"show_picker","profileIDs":[false]}"#,
        #"{"operation":"show_picker","profileIDs":["a","a"]}"#,
        #"{"operation":"show_picker","profileIDs":["bad space"]}"#,
        #"{"operation":"show_picker","profileIDs":["אביזר"]}"#,
        #"{"operation":"show_picker","profileIDs":"test.profile"}"#
    ])
    func explicitBoundedLogicalProfilesAreRequired(_ json: String) throws {
        #expect(throws: HanlinAppleAccessorySetupError.self) { try HanlinAppleAccessorySetupRequest.decode(json) }
    }

    @Test(arguments: ["", "180D", "d32cf0b609644f83919e98740f5c6954", "Ｄ32CF0B6-0964-4F83-919E-98740F5C6954"])
    func accessoryIdentityRejectsAliasesAndLookalikes(_ id: String) throws {
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("accessoryID")) {
            try HanlinAppleAccessorySetupRequest(operation: .removeAccessory, accessoryID: id).validate()
        }
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity, 0, -1, 301])
    func timeoutIsFinitePositiveAndTrusted(_ seconds: Double) throws {
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("timeoutSeconds")) {
            try HanlinAppleAccessorySetupRequest(operation: .accessories, timeoutSeconds: seconds).validate()
        }
    }

    @Test
    func trustedPolicyMayBeChangedWithoutChangingProductSemantics() throws {
        let policy = HanlinAppleAccessorySetupBudget(maximumProfiles: 300, maximumTimeoutSeconds: 900)
        let request = HanlinAppleAccessorySetupRequest(operation: .showPicker,
            profileIDs: (0..<257).map { "profile.\($0)" }, timeoutSeconds: 600)
        try request.validate(budget: policy)
        let json = try request.encodedJSON(budget: policy)
        let decoded = try HanlinAppleAccessorySetupRequest.decode(json, budget: policy)
        #expect(decoded == request)
        #expect(throws: HanlinAppleAccessorySetupError.self) { try request.validate() }
    }

    @Test(arguments: [
        HanlinAppleAccessorySetupBudget(maximumWireBytes: 0),
        .init(maximumTextBytes: -1), .init(maximumTotalTextBytes: 0), .init(maximumProfiles: 0),
        .init(maximumAccessories: 0), .init(maximumEvents: 0),
        .init(maximumTimeoutSeconds: .infinity), .init(cleanupTimeoutSeconds: 0),
        .init(maximumTimeoutSeconds: Double.greatestFiniteMagnitude)
    ])
    func malformedTrustedPolicyIsRejected(_ budget: HanlinAppleAccessorySetupBudget) throws {
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("invalid_trusted_budget")) { try budget.validate() }
    }

    @Test
    func wireAdmissionPrecedesMalformedJSONAndCountsUTF8() throws {
        let json = String(repeating: "א", count: 20)
        #expect(json.utf8.count == 40)
        let budget = HanlinAppleAccessorySetupBudget(maximumWireBytes: 39)
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("request_wire_bytes")) {
            try HanlinAppleAccessorySetupRequest.decode(json, budget: budget)
        }
        let valid = #"{"operation":"capabilities"}"#
        let exact = HanlinAppleAccessorySetupBudget(maximumWireBytes: valid.utf8.count)
        let request = try HanlinAppleAccessorySetupRequest.decode(valid, budget: exact)
        #expect(request.operation == .capabilities)
    }

    @Test
    func collectionCountPrecedesMalformedProfileRowBridge() throws {
        let policy = HanlinAppleAccessorySetupBudget(maximumProfiles: 1)
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("profileIDs")) {
            try HanlinAppleAccessorySetupRequest.decode(
                #"{"operation":"show_picker","profileIDs":[{"bad":true},"test.profile"]}"#, budget: policy)
        }
    }

    @Test
    func typedStringsAndCollectionAreAdmittedBeforeEncoding() throws {
        let tooLong = HanlinAppleAccessorySetupRequest(operation: .showPicker,
            profileIDs: [String(repeating: "a", count: 257)])
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("text_bytes")) {
            try tooLong.encodedJSON(budget: .init(maximumTextBytes: 256))
        }
        let tooMany = HanlinAppleAccessorySetupRequest(operation: .showPicker, profileIDs: ["a", "b"])
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("profileIDs")) {
            try tooMany.validate(budget: .init(maximumProfiles: 1))
        }
        #expect(throws: HanlinAppleAccessorySetupError.invalidRequest("text_bytes")) {
            try tooMany.validate(budget: .init(maximumTotalTextBytes: 1))
        }
    }

    @Test(arguments: [
        "NSAccessorySetupKitSupports", "NSAccessorySetupBluetoothServices",
        "NSAccessorySetupBluetoothNames", "NSAccessorySetupBluetoothCompanyIdentifiers"
    ])
    func missingActualBundleDeclarationsFailBeforeNativeConstruction(_ key: String) throws {
        var info = Self.info()
        info.removeValue(forKey: key)
        #expect(throws: HanlinAppleAccessorySetupError.invalidConfiguration("bundle_" + key)) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate([Self.profile()], info: info, budget: .standard)
        }
    }

    @Test(arguments: ["service", "name", "company"])
    func everyUsedFilterMustActuallyBeDeclared(_ field: String) throws {
        var info = Self.info()
        if field == "service" { info["NSAccessorySetupBluetoothServices"] = ["180F"] }
        if field == "name" { info["NSAccessorySetupBluetoothNames"] = ["Different"] }
        if field == "company" { info["NSAccessorySetupBluetoothCompanyIdentifiers"] = ["0001"] }
        #expect(throws: HanlinAppleAccessorySetupError.self) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate([Self.profile()], info: info, budget: .standard)
        }
    }

    @Test(arguments: [
        HanlinAppleAccessorySetupProfileIdentity(id: "", displayName: "Test", bluetoothServiceUUID: "180D", bluetoothNameSubstring: "Test"),
        .init(id: "test", displayName: " ", bluetoothServiceUUID: "180D", bluetoothNameSubstring: "Test"),
        .init(id: "test", displayName: "Test", bluetoothServiceUUID: "12345678", bluetoothNameSubstring: "Test"),
        .init(id: "test", displayName: "Test", bluetoothServiceUUID: "180D", bluetoothNameSubstring: ""),
        .init(id: "test", displayName: "Test", bluetoothServiceUUID: "Ｇ80D", bluetoothNameSubstring: "Test")
    ])
    func trustedProfilesStillNeedNativeCompatibleIdentities(_ profile: HanlinAppleAccessorySetupProfileIdentity) throws {
        #expect(throws: HanlinAppleAccessorySetupError.self) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate([profile], info: Self.info(), budget: .standard)
        }
    }

    @Test
    func configuredDuplicateAndOversizedCollectionsFailBeforeNativeMapping() throws {
        #expect(throws: HanlinAppleAccessorySetupError.invalidConfiguration("duplicate_profileID")) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate(
                [Self.profile(), Self.profile()], info: Self.info(), budget: .standard)
        }
        #expect(throws: HanlinAppleAccessorySetupError.invalidConfiguration("profile_count")) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate(
                [Self.profile(), Self.profile()], info: [:], budget: .init(maximumProfiles: 1))
        }
        var info = Self.info()
        info["NSAccessorySetupBluetoothNames"] = ["one", "two"]
        #expect(throws: HanlinAppleAccessorySetupError.invalidConfiguration("bundle_NSAccessorySetupBluetoothNames")) {
            try HanlinAppleAccessorySetupConfigurationValidation.validate([Self.profile()], info: info,
                                                                           budget: .init(maximumProfiles: 1))
        }
    }

    @Test
    func exactDeclaredFiltersAndNativeUUIDAliasesAreAccepted() throws {
        try HanlinAppleAccessorySetupConfigurationValidation.validate([Self.profile()], info: Self.info(), budget: .standard)
        #if canImport(CoreBluetooth)
        var info = Self.info()
        info["NSAccessorySetupBluetoothServices"] = ["0000180D-0000-1000-8000-00805F9B34FB"]
        try HanlinAppleAccessorySetupConfigurationValidation.validate([Self.profile()], info: info, budget: .standard)
        #expect(CBUUID(string: "180D") == CBUUID(string: "0000180D-0000-1000-8000-00805F9B34FB"))
        #endif
    }

    @Test @MainActor
    func passiveMissingConfigurationNeverClaimsSessionOrRadio() {
        let result = HanlinAppleBluetoothService.accessorySetupCapabilities()
        #expect(!result.configurationProvided)
        #expect(!result.configurationValid)
        #expect(result.configuredProfileCount == 0)
        #expect(result.configuredProfiles.isEmpty)
        #expect(result.configurationIssues == ["configuration_missing"])
        #expect(result.configuredOperations == [.capabilities])
        #expect(!result.nativeSessionCreated)
        #expect(!result.hardwareSupportObserved)
        #expect(result.requiresCurrentUISession && result.requiresPhysicalDevice)
    }

    @Test @MainActor
    func cancellationBeforeEntryDoesNotTouchTheLiveContext() async throws {
        let flag = AccessorySetupContextObservation()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleBluetoothService.executeAccessorySetup(
                .init(operation: .accessories), configuration: .init(profiles: []),
                context: .init { flag.touched = true })
        }
        do { _ = try await task.value; Issue.record("Expected original current-task cancellation") }
        catch is CancellationError {}
        #expect(!flag.touched)
    }

    @Test @MainActor
    func revokedOriginalContextFailsBeforeConfigurationOrNativeSession() async throws {
        do {
            _ = try await HanlinAppleBluetoothService.executeAccessorySetup(
                .init(operation: .accessories), configuration: .init(profiles: []),
                context: .init { throw AccessorySetupFixtureError.revoked })
            Issue.record("Expected original context failure")
        } catch AccessorySetupFixtureError.revoked {}
    }

    @Test(arguments: HanlinAppleAccessorySetupTermination.allCases)
    func firstTerminationSurvivesALateNativeAcknowledgement(_ cause: HanlinAppleAccessorySetupTermination) {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        state.finish(cause)
        state.completed(nil)
        state.finish(.completed)
        state.observed(.invalidated)
        let result = Self.receipt(state)
        #expect(result.termination == cause)
        #expect(result.completionObserved)
        #expect(result.completionSucceeded == true)
        #expect(result.effectState == .nativeAcknowledged)
        #expect(result.invalidationObserved)
        #expect(result.responseLimitExceeded == (cause == .responseLimitExceeded))
        #expect(!result.automaticRetryAllowed)
    }

    @Test(arguments: [false, true])
    func MissingAndFailedNativeAcknowledgementRemainDifferent(_ callback: Bool) {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        state.finish(.cancelled)
        if callback { state.completed(.init(NSError(domain: "TestNative", code: 700))) }
        let result = Self.receipt(state)
        #expect(result.termination == .cancelled)
        #expect(result.effectState == (callback ? .failedOutcomeUnknown : .submittedOutcomeUnknown))
        #expect(result.completionSucceeded == (callback ? false : nil))
        #expect(result.completionError?.code == (callback ? "700" : nil))
    }

    @Test(arguments: HanlinAppleAccessorySetupTermination.allCases)
    func redactionPreservesFirstCauseAndRealEffectFacts(_ cause: HanlinAppleAccessorySetupTermination) {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        state.activationObserved = true
        state.completed(nil)
        state.finish(cause)
        state.observed(.accessoryAdded)
        state.observed(.accessoryRemoved)
        state.observed(.pickerPresented)
        state.observed(.pickerDismissed)
        state.invalidationRequested = true
        state.cleanupDeadlineExpired = true
        let original = Self.receipt(state)
        let redacted = original.redactingForContextFailure(AccessorySetupFixtureError.revoked)
        #expect(redacted.termination == original.termination)
        #expect(redacted.effectState == original.effectState)
        #expect(redacted.actionSubmitted && redacted.completionObserved && redacted.completionSucceeded == true)
        #expect(redacted.accessoryAddedObserved && redacted.accessoryRemovedObserved)
        #expect(redacted.pickerPresented && redacted.pickerDismissed)
        #expect(redacted.invalidationRequested && redacted.cleanupDeadlineExpired)
        #expect(redacted.responseLimitExceeded == original.responseLimitExceeded)
        #expect(redacted.targetAccessoryID == nil)
        #expect(redacted.accessories.isEmpty && redacted.events.isEmpty)
        #expect(redacted.contextError != nil)
        #expect(original.targetAccessoryID == Self.id && !original.accessories.isEmpty)
    }

    @Test
    func outputBudgetFailureDuringCleanupRemainsVisibleWithoutReplacingFirstCause() {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        state.completed(nil)
        state.finish(.completed)
        state.finish(.responseLimitExceeded)
        let receipt = Self.receipt(state)
        #expect(receipt.termination == .completed)
        #expect(receipt.responseLimitExceeded)
        #expect(receipt.effectState == .nativeAcknowledged)
    }

    @Test
    func receiptObservationsDoNotInventPairingFromPickerPresentation() {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        state.observed(.pickerPresented)
        state.observed(.pickerDismissed)
        state.finish(.timedOut)
        let result = Self.receipt(state)
        #expect(result.pickerPresented && result.pickerDismissed)
        #expect(!result.accessoryAddedObserved)
        #expect(!result.completionObserved)
        #expect(result.effectState == .submittedOutcomeUnknown)
    }

    @Test
    func firstCompletionAndContextErrorRemainStable() {
        var state = HanlinAppleAccessorySetupObservation()
        state.actionSubmitted = true
        let originalError = HanlinAppleBluetoothNativeError(NSError(domain: "OriginalNative", code: -8))
        state.completed(originalError)
        state.completed(nil)
        state.finish(.failed, error: originalError)
        let original = Self.receipt(state).redactingForContextFailure(NSError(domain: "FirstHost", code: 1))
        let again = original.redactingForContextFailure(NSError(domain: "LaterHost", code: 2))
        #expect(again.completionError == originalError)
        #expect(again.completionSucceeded == false)
        #expect(again.contextError == original.contextError)
        #expect(again.termination == .failed)
    }

    @Test(arguments: [Int.min, Int.max])
    func nativeErrorCodesRemainExactDecimalStrings(_ code: Int) throws {
        let value = HanlinAppleBluetoothNativeError(NSError(domain: "NativeFixture", code: code))
        let object = try Self.object(value)
        #expect(object["code"] as? String == String(code))
        #expect(object["code"] as? NSNumber == nil)
    }

    @Test
    func canonicalDTOTransportPreservesFractionalNativeDates() throws {
        let receipt = Self.receipt(HanlinAppleAccessorySetupObservation())
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(receipt)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let text = try #require(object["startedAt"] as? String)
        #expect(text.contains(".125"))
        let events = try #require(object["events"] as? [[String: Any]])
        #expect((events.first?["receivedAt"] as? String)?.contains(".125") == true)
    }

    @Test(arguments: HanlinAppleAccessorySetupOperation.allCases)
    func descriptorsKeepOriginalOperationAndStrictInputSchema(_ operation: HanlinAppleAccessorySetupOperation) throws {
        let entry = try #require(HanlinAppleCapabilityCatalog.accessorySetupOperations
            .first { $0.operationID == operation.operationID })
        #expect(entry.family == "accessory_setup")
        let schema = try entry.requestSchemaObject()
        #expect(schema["additionalProperties"] as? Bool == false)
        let fields = try #require(schema["properties"] as? [String: Any])
        #expect(Set(fields.keys) == operation.requestKeys)
        #expect(fields["configuration"] == nil && fields["productImage"] == nil && fields["grant"] == nil)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["HANLIN_ACCESSORY_SETUP_OUTPUT"] != nil,
                   "Requires the owned native schema/TypeScript export directory."))
    @MainActor
    func exportOriginalSchemasDTOProjectionsAndGeneratedTypeScript() throws {
        let output = try #require(ProcessInfo.processInfo.environment["HANLIN_ACCESSORY_SETUP_OUTPUT"])
        let root = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = HanlinAppleCapabilityCatalog.accessorySetupOperations
        var schemas: [String: Any] = [:]
        var valid: [[String: Any]] = []
        var invalid: [[String: Any]] = []
        for operation in HanlinAppleAccessorySetupOperation.allCases {
            let entry = try #require(entries.first { $0.operationID == operation.operationID })
            let key = operation.rawValue
            schemas[key + "Request"] = try entry.requestSchemaObject()
            schemas[key + "Response"] = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))
            let request = try Self.object(Self.request(operation))
            valid.append(["schema": key + "Request", "kind": "originalRequestDTO", "value": request])
            var bad = request; bad["configuration"] = ["profiles": []]
            invalid.append(["schema": key + "Request", "value": bad])
            bad = request; bad["timeoutSeconds"] = NSNull()
            invalid.append(["schema": key + "Request", "value": bad])
            let response: [String: Any]
            if operation == .capabilities {
                response = try Self.object(HanlinAppleBluetoothService.accessorySetupCapabilities())
            } else {
                var state = HanlinAppleAccessorySetupObservation()
                state.activationObserved = true
                if operation != .accessories { state.actionSubmitted = true; state.completed(nil) }
                state.finish(.completed)
                state.invalidationRequested = true; state.observed(.invalidated)
                response = try Self.object(state.result(request: Self.request(operation),
                    startedAt: Self.instant, finishedAt: Self.instant, sessionCreated: true, accessories: [], events: []))
            }
            valid.append(["schema": key + "Response", "kind": operation == .capabilities ?
                "actualPassiveServiceFacts" : "originalReceiptValueProjection_notPhysicalCallback", "value": response])
            var wrong = response
            if operation == .capabilities { wrong["nativeSessionCreated"] = true }
            else { wrong["automaticRetryAllowed"] = true }
            invalid.append(["schema": key + "Response", "value": wrong])
        }
        var submitted = HanlinAppleAccessorySetupObservation()
        submitted.actionSubmitted = true
        submitted.finish(.cancelled)
        var missingAck = try Self.object(Self.receipt(submitted))
        missingAck["completionSucceeded"] = true
        invalid.append(["schema": "remove_accessoryResponse", "value": missingAck])
        missingAck.removeValue(forKey: "completionSucceeded")
        missingAck["effectState"] = "native_acknowledged"
        invalid.append(["schema": "remove_accessoryResponse", "value": missingAck])
        submitted.completed(nil)
        var acknowledged = try Self.object(Self.receipt(submitted))
        acknowledged["contextError"] = ["domain": "HostFixture", "code": "1"]
        invalid.append(["schema": "remove_accessoryResponse", "value": acknowledged])
        acknowledged.removeValue(forKey: "contextError")
        acknowledged["completionError"] = ["domain": "NativeFixture", "code": 9]
        invalid.append(["schema": "remove_accessoryResponse", "value": acknowledged])
        var failed = submitted
        failed.completionError = .init(NSError(domain: "NativeFixture", code: -1))
        var wrongSuccess = try Self.object(Self.receipt(failed))
        wrongSuccess["completionSucceeded"] = true
        invalid.append(["schema": "remove_accessoryResponse", "value": wrongSuccess])
        for cause in HanlinAppleAccessorySetupTermination.allCases {
            var state = HanlinAppleAccessorySetupObservation()
            state.actionSubmitted = true; state.finish(cause); state.completed(nil)
            let value = Self.receipt(state).redactingForContextFailure(AccessorySetupFixtureError.revoked)
            valid.append(["schema": "remove_accessoryResponse", "kind": "revokedLateAckProjection", "value": try Self.object(value)])
        }
        let artifacts: [String: Any] = ["schemas": schemas, "valid": valid, "invalid": invalid,
            "qualification": "Native Swift values and original projections; no physical picker/session/acknowledgement was executed."]
        try JSONSerialization.data(withJSONObject: artifacts, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("accessory-setup-fixtures.json"))
        try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
            .write(to: root.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try Self.typeScript.write(to: root.appendingPathComponent("accessory-setup-acceptance.ts"),
                                 atomically: true, encoding: .utf8)
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
    @Test(arguments: [false, true]) @MainActor
    func nativeDisplayItemConstructorsPreserveTrustedFiltersWithoutASession(_ pairing: Bool) throws {
        if #available(iOS 18.0, *) {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { renderer in
                UIColor.blue.setFill()
                renderer.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            }
            let identity = Self.profile(pairing: pairing)
            let profile = HanlinAppleAccessorySetupProfile(identity: identity, productImage: image)
            let item = HanlinAppleBluetoothService.accessorySetupDisplayItem(profile)
            #expect(item.name == identity.displayName)
            #expect(item.productImage.size == image.size)
            #expect(item.descriptor.bluetoothServiceUUID == CBUUID(string: "180D"))
            #expect(item.descriptor.bluetoothNameSubstring == "Hanlin-Test")
            #expect(item.descriptor.bluetoothCompanyIdentifier.rawValue == 0x004C)
            #expect(item.descriptor.supportedOptions.contains(.bluetoothPairingLE) == pairing)
            #expect(item.setupOptions.isEmpty)
            #expect(item.renameOptions.isEmpty)
        } else { Issue.record("Native constructor gate requires the actual iOS18+ SDK/runtime") }
    }
    #endif

    private static func request(_ operation: HanlinAppleAccessorySetupOperation) -> HanlinAppleAccessorySetupRequest {
        switch operation {
        case .capabilities: .init(operation: operation)
        case .accessories: .init(operation: operation, timeoutSeconds: 10)
        case .showPicker: .init(operation: operation, profileIDs: ["test.profile"], timeoutSeconds: 10)
        case .renameAccessory, .removeAccessory: .init(operation: operation, accessoryID: id, timeoutSeconds: 10)
        }
    }
    private static func profile(pairing: Bool = false) -> HanlinAppleAccessorySetupProfileIdentity {
        .init(id: "test.profile", displayName: "Native constructor fixture", bluetoothServiceUUID: "180D",
              bluetoothNameSubstring: "Hanlin-Test", bluetoothCompanyIdentifier: 0x004C, supportsLEPairing: pairing)
    }
    private static func info() -> [String: Any] {
        ["NSAccessorySetupKitSupports": ["Bluetooth"], "NSAccessorySetupBluetoothServices": ["180D"],
         "NSAccessorySetupBluetoothNames": ["Hanlin-Test"], "NSAccessorySetupBluetoothCompanyIdentifiers": ["004C"]]
    }
    private static func receipt(_ state: HanlinAppleAccessorySetupObservation) -> HanlinAppleAccessorySetupResult {
        let accessory = HanlinAppleAccessorySetupAccessory(bluetoothIdentifier: id, displayName: "Value fixture",
            authorization: .awaitingAuthorization, nativeStateRawValue: "10")
        let event = HanlinAppleAccessorySetupEvent(kind: .accessoryAdded, nativeTypeRawValue: "30",
                                                   receivedAt: instant, accessory: accessory)
        return state.result(request: request(.removeAccessory), startedAt: instant, finishedAt: instant,
                            sessionCreated: true, accessories: [accessory], events: [event])
    }
    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try HanlinAppleJSONValueTransport.encodedDTOData(value)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static let typeScript = """
    import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';
    const facts: HanlinAppleParameters<'accessory_setup.capabilities'> = { operation: 'capabilities' };
    const list: HanlinAppleParameters<'accessory_setup.accessories'> = { operation: 'accessories' };
    const picker: HanlinAppleParameters<'accessory_setup.show_picker'> = { operation: 'show_picker', profileIDs: ['host.profile'] };
    const rename: HanlinAppleParameters<'accessory_setup.rename_accessory'> = { operation: 'rename_accessory', accessoryID: 'D32CF0B6-0964-4F83-919E-98740F5C6954' };
    const remove: HanlinAppleParameters<'accessory_setup.remove_accessory'> = { operation: 'remove_accessory', accessoryID: rename.accessoryID };
    declare const result: HanlinAppleResult<'accessory_setup.remove_accessory'>;
    const retry: false = result.automaticRetryAllowed;
    const observed: boolean = result.completionObserved;
    const successful: boolean | undefined = result.completionSucceeded;
    const state: 'not_submitted' | 'submitted_outcome_unknown' | 'native_acknowledged' | 'failed_outcome_unknown' = result.effectState;
    const exactErrorCode: string | undefined = result.completionError?.code;
    // @ts-expect-error: native host configuration is never request data
    const config: HanlinAppleParameters<'accessory_setup.show_picker'> = { ...picker, configuration: {} };
    // @ts-expect-error: picker requires explicit logical profiles
    const all: HanlinAppleParameters<'accessory_setup.show_picker'> = { operation: 'show_picker' };
    // @ts-expect-error: native rename receives an exact accessory identity
    const missing: HanlinAppleParameters<'accessory_setup.rename_accessory'> = { operation: 'rename_accessory' };
    // @ts-expect-error: a new name is chosen in native system UI
    const supplied: HanlinAppleParameters<'accessory_setup.rename_accessory'> = { ...rename, newName: 'injected' };
    // @ts-expect-error: passive facts never accept an operation timeout
    const passive: HanlinAppleParameters<'accessory_setup.capabilities'> = { ...facts, timeoutSeconds: 10 };
    // @ts-expect-error: omitted timeout does not mean null
    const nullTimeout: HanlinAppleParameters<'accessory_setup.accessories'> = { ...list, timeoutSeconds: null };
    // @ts-expect-error: exact optional properties reject explicit undefined
    const undefinedTimeout: HanlinAppleParameters<'accessory_setup.accessories'> = { ...list, timeoutSeconds: undefined };
    // @ts-expect-error: a receipt never permits automatic retry
    const replay: true = result.automaticRetryAllowed;
    // @ts-expect-error: native integer codes are exact decimal strings
    const lossy: number | undefined = result.completionError?.code;
    void [facts, list, picker, rename, remove, retry, observed, successful, state, exactErrorCode, config, all, missing, supplied, passive, nullTimeout, undefinedTimeout, replay, lossy];
    """
}

@MainActor private final class AccessorySetupContextObservation { var touched = false }
private enum AccessorySetupFixtureError: Error { case revoked }
