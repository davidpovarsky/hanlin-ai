#if canImport(CoreBluetooth) && (os(iOS) || os(macOS))
import Foundation
import CoreBluetooth
import Testing
@testable import HanlinScriptDeviceServices

/// Only native value constructors are used. No central/peripheral manager,
/// radio operation, authorization prompt or physical accessory is created.
@MainActor
struct HanlinAppleBluetoothTests {
    private static let identifier = "B4066CC3-596B-4C58-9BF3-E72F00B9CF3A"
    private static let bytes = Data([0, 255, 17])
    private static let date = Date(timeIntervalSince1970: 1_796_390_000.125)

    @Test(arguments: HanlinAppleBluetoothOperation.allCases)
    func strictOperationRequestsRoundTripWithoutAuthority(_ operation: HanlinAppleBluetoothOperation) throws {
        let value = Self.request(operation)
        let json = try value.encodedJSON()
        let restored = try HanlinAppleBluetoothRequest.decode(json)
        #expect(restored == value)
        #expect(operation.operationID == "bluetooth." + operation.rawValue)
    }

    @Test(arguments: [
        #"{}"#, #"[]"#, #"{"operation":"pair"}"#,
        #"{"operation":"capabilities","timeoutSeconds":1}"#,
        #"{"operation":"request_authorization","grant":true}"#,
        #"{"operation":"request_authorization","canPresentUI":true}"#,
        #"{"operation":"request_authorization","requireCurrent":true}"#,
        #"{"operation":"request_authorization","timeoutSeconds":null}"#,
        #"{"operation":"request_authorization","timeoutSeconds":true}"#,
        #"{"operation":"scan"}"#,
        #"{"operation":"scan","serviceUUIDs":[]}"#,
        #"{"operation":"scan","serviceUUIDs":["180D"],"filePath":"/tmp/value"}"#,
        #"{"operation":"scan","serviceUUIDs":["180D"],"maximumResults":0}"#,
        #"{"operation":"scan","serviceUUIDs":["180D"],"maximumResults":65}"#,
        #"{"operation":"scan","serviceUUIDs":["180D"],"maximumResults":true}"#,
        #"{"operation":"discover","serviceUUIDs":["180D"]}"#,
        #"{"operation":"read_characteristic","peripheralID":"180D","serviceUUID":"180D","characteristicUUID":"2A37"}"#,
        #"{"operation":"write_characteristic","peripheralID":"B4066CC3-596B-4C58-9BF3-E72F00B9CF3A","serviceUUID":"180D","characteristicUUID":"2A37"}"#,
        #"{"operation":"observe_characteristic","peripheralID":"B4066CC3-596B-4C58-9BF3-E72F00B9CF3A","serviceUUID":"180D","characteristicUUID":"2A37","maximumValues":65}"#
    ])
    func malformedUnknownOrConflictingWireIsRejected(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleBluetoothRequest.decode(json) }
    }

    @Test(arguments: [Double.nan, Double.infinity, -1.0, 0.0, 60.000_001])
    func timeoutMustBeFinitePositiveAndBounded(_ seconds: Double) {
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest(operation: .requestAuthorization, timeoutSeconds: seconds).validate()
        }
    }

    @Test
    func UTF8WireAdmissionPrecedesJSONParsingAndDataAllocation() throws {
        let budget = try HanlinAppleBluetoothBudget(maximumWireBytes: 8)
        let unicode = String(repeating: "א", count: 5)
        #expect(unicode.count == 5 && unicode.utf8.count == 10)
        #expect(throws: HanlinAppleBluetoothError.invalidRequest("wire_byte_budget")) {
            try HanlinAppleBluetoothRequest.decode(unicode, budget: budget)
        }
        try HanlinAppleBluetoothRequest.validateWireByteCount(String(repeating: "א", count: 4), budget: budget)
        #expect(throws: (any Error).self) { try Self.request(.capabilities).encodedJSON(budget: budget) }
    }

    @Test(arguments: [0, 1, 2, 3, 4, 5, 6])
    func trustedPolicyOnlyTightensBounds(_ choice: Int) {
        #expect(throws: (any Error).self) {
            switch choice {
            case 0: _ = try HanlinAppleBluetoothBudget(maximumWireBytes: 262_145)
            case 1: _ = try HanlinAppleBluetoothBudget(maximumValueBytes: 65_537)
            case 2: _ = try HanlinAppleBluetoothBudget(maximumAggregateValueBytes: 262_145)
            case 3: _ = try HanlinAppleBluetoothBudget(maximumServiceUUIDs: 17)
            case 4: _ = try HanlinAppleBluetoothBudget(maximumValues: 0)
            case 5: _ = try HanlinAppleBluetoothBudget(maximumTimeoutSeconds: .infinity)
            default: _ = try HanlinAppleBluetoothBudget(cleanupWaitSeconds: 2.000_001)
            }
        }
    }

    @Test
    func TightenedDefaultsAndNativeCollectionsRemainBounded() throws {
        let budget = try HanlinAppleBluetoothBudget(maximumValueBytes: 3, maximumAggregateValueBytes: 6,
            maximumServiceUUIDs: 1, maximumPeripherals: 2, maximumCharacteristics: 2,
            maximumValues: 2, maximumTimeoutSeconds: 0.25, cleanupWaitSeconds: 0.1)
        #expect(Self.request(.requestAuthorization).effectiveTimeout(budget: budget) == 0.25)
        #expect(Self.request(.scan).effectiveTimeout(budget: budget) == 0.25)
        try Self.request(.scan).validate(budget: budget)
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest(operation: .scan, serviceUUIDs: ["180D", "180F"]).validate(budget: budget)
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest(operation: .scan, serviceUUIDs: ["180D"], maximumResults: 3).validate(budget: budget)
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest(operation: .observeCharacteristic, peripheralID: Self.identifier,
                serviceUUID: "180D", characteristicUUID: "2A37", maximumValues: 3).validate(budget: budget)
        }
    }

    @Test(arguments: ["", "18", "180G", " 180D", "180D\n", "１８０Ｄ",
                      "0000180D-0000-1000-8000-00805F9B34F", "0000180D/0000-1000-8000-00805F9B34FB"])
    func malformedUUIDIsRejectedBeforeNativeConstructor(_ text: String) {
        #expect(!HanlinAppleBluetoothRequest.isBluetoothUUID(text))
        #expect(throws: (any Error).self) { try HanlinAppleBluetoothService.nativeUUID(text) }
    }

    @Test(arguments: [0, 1, 2])
    func oversizedTypedUUIDsRejectBeforeNativeValueConstruction(_ choice: Int) {
        let oversized = String(repeating: "A", count: 262_145)
        let request: HanlinAppleBluetoothRequest
        let reason: String
        switch choice {
        case 0:
            request = .init(operation: .scan, serviceUUIDs: [oversized])
            reason = "bounded_unique_service_uuids"
        case 1:
            request = .init(operation: .readCharacteristic, peripheralID: Self.identifier,
                            serviceUUID: oversized, characteristicUUID: "2A37")
            reason = "service_uuid"
        default:
            request = .init(operation: .readCharacteristic, peripheralID: Self.identifier,
                            serviceUUID: "180D", characteristicUUID: oversized)
            reason = "characteristic_uuid"
        }
        #expect(throws: HanlinAppleBluetoothError.invalidRequest(reason)) {
            try request.validate()
        }
    }

    @Test
    func nativeUUIDAliasesUseAppleEqualityAndRejectAmbiguousFilters() throws {
        let short = try HanlinAppleBluetoothService.nativeUUID("180D")
        let wide = try HanlinAppleBluetoothService.nativeUUID("0000180D")
        let full = try HanlinAppleBluetoothService.nativeUUID("0000180D-0000-1000-8000-00805F9B34FB")
        #expect(short == wide && wide == full)
        #expect(throws: HanlinAppleBluetoothError.invalidRequest("duplicate_native_uuid_alias")) {
            try HanlinAppleBluetoothService.nativeUUIDs(["180D", "0000180D-0000-1000-8000-00805F9B34FB"])
        }
        #expect(HanlinAppleBluetoothRequest.isPeripheralIdentifier(Self.identifier))
        #expect(!HanlinAppleBluetoothRequest.isPeripheralIdentifier("180D"))
    }

    @Test(arguments: ["AQ", "AQ==\n", "AB==", "%%%= ", "é==="])
    func bytesRequireCanonicalBase64(_ invalid: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest.canonicalBytes(invalid, maximum: 65_536)
        }
    }

    @Test
    func canonicalByteBoundaryAllowsEmptyAndRejectsDecodedOverflow() throws {
        let empty = try HanlinAppleBluetoothRequest.canonicalBytes("", maximum: 3)
        let exact = try HanlinAppleBluetoothRequest.canonicalBytes(Self.bytes.base64EncodedString(), maximum: 3)
        #expect(empty.isEmpty && exact == Self.bytes)
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest.canonicalBytes(Data([0, 1, 2, 3]).base64EncodedString(), maximum: 3)
        }
        let boundary = Data(repeating: 255, count: 65_536)
        let restored = try HanlinAppleBluetoothRequest.canonicalBytes(boundary.base64EncodedString(), maximum: 65_536)
        #expect(restored == boundary)
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothRequest.canonicalBytes(Data(repeating: 255, count: 65_537).base64EncodedString(),
                                                          maximum: 65_536)
        }
    }

    @Test
    func actualNativeServiceAndCharacteristicSelectionRejectsAmbiguity() throws {
        let heart = CBMutableService(type: CBUUID(string: "180D"), primary: true)
        let battery = CBMutableService(type: CBUUID(string: "180F"), primary: false)
        let duplicate = CBMutableService(type: CBUUID(string: "180D"), primary: false)
        let selected = try HanlinAppleBluetoothService.selectNativeService([battery, heart], uuid: CBUUID(string: "180D"))
        #expect(selected === heart)
        #expect(throws: HanlinAppleBluetoothError.nativeIdentityNotFound) {
            try HanlinAppleBluetoothService.selectNativeService([battery], uuid: CBUUID(string: "180D"))
        }
        #expect(throws: HanlinAppleBluetoothError.ambiguousNativeIdentity) {
            try HanlinAppleBluetoothService.selectNativeService([heart, duplicate], uuid: CBUUID(string: "180D"))
        }
        let value = Self.nativeCharacteristic()
        let other = Self.nativeCharacteristic()
        let picked = try HanlinAppleBluetoothService.selectNativeCharacteristic([value], uuid: CBUUID(string: "2A37"))
        #expect(picked === value)
        #expect(throws: HanlinAppleBluetoothError.ambiguousNativeIdentity) {
            try HanlinAppleBluetoothService.selectNativeCharacteristic([value, other], uuid: CBUUID(string: "2A37"))
        }
        #expect(throws: HanlinAppleBluetoothError.nativeIdentityNotFound) {
            try HanlinAppleBluetoothService.selectNativeCharacteristic([value], uuid: CBUUID(string: "2A19"))
        }
    }

    @Test
    func actualNativePropertiesAndServiceProjectionPreserveValues() throws {
        let native = Self.nativeCharacteristic()
        let projected = HanlinAppleBluetoothService.projectNativeCharacteristic(native)
        #expect(projected.uuid == native.uuid.uuidString)
        #expect(projected.nativePropertiesRawValue == String(native.properties.rawValue))
        #expect(projected.properties == ["read", "write_with_response", "notify"])
        #expect(projected.isNotifying == native.isNotifying)
        let service = CBMutableService(type: CBUUID(string: "180D"), primary: true)
        service.characteristics = [native]
        let result = try HanlinAppleBluetoothService.projectNativeService(service, maximumCharacteristics: 1)
        #expect(result.uuid == service.uuid.uuidString && result.isPrimary == service.isPrimary)
        #expect(result.characteristics == [projected])
        #expect(throws: HanlinAppleBluetoothError.responseLimitExceeded) {
            try HanlinAppleBluetoothService.projectNativeService(service, maximumCharacteristics: 0)
        }
    }

    @Test(arguments: [0, 1, 2])
    func actualValueProjectionEnforcesByteAggregateAndSequenceBounds(_ choice: Int) throws {
        let budget = try HanlinAppleBluetoothBudget(maximumValueBytes: 3, maximumAggregateValueBytes: 3, maximumValues: 1)
        #expect(throws: HanlinAppleBluetoothError.responseLimitExceeded) {
            switch choice {
            case 0:
                _ = try HanlinAppleBluetoothService.projectNativeValue(Data([0, 1, 2, 3]), sequence: 0,
                    receivedAt: Self.date, budget: budget, remainingBytes: 3)
            case 1:
                _ = try HanlinAppleBluetoothService.projectNativeValue(Self.bytes, sequence: 0,
                    receivedAt: Self.date, budget: budget, remainingBytes: 2)
            default:
                _ = try HanlinAppleBluetoothService.projectNativeValue(Self.bytes, sequence: 1,
                    receivedAt: Self.date, budget: budget, remainingBytes: 3)
            }
        }
    }

    @Test
    func emptyNativeValueIsNotAnInventedMissingValueAndDateKeepsPrecision() throws {
        let value = try HanlinAppleBluetoothService.projectNativeValue(Data(), sequence: 0,
            receivedAt: Self.date, budget: .standard, remainingBytes: 262_144)
        #expect(value.byteCount == 0 && value.valueBase64 == "")
        let object = try Self.object(value)
        let date = try #require(object["receivedAt"] as? String)
        #expect(date.contains(".125"))
        let receipt = try Self.object(Self.receipt(.readCharacteristic))
        let start = try #require(receipt["startedAt"] as? String)
        let end = try #require(receipt["finishedAt"] as? String)
        #expect(start.contains(".125") && end.contains(".625"))
    }

    @Test(arguments: [-128, -42, 0, 127])
    func nativeAdvertisementPreservesUnknownRSSIAndExplicitFalse(_ rssi: Int) throws {
        let value = try HanlinAppleBluetoothService.projectAdvertisement(
            identifier: UUID(uuidString: Self.identifier)!, name: nil,
            advertisement: [CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: "180D")],
                            CBAdvertisementDataIsConnectable: NSNumber(value: false),
                            CBAdvertisementDataLocalNameKey: "אביזר"],
            rssi: NSNumber(value: rssi), budget: .standard)
        #expect(value.identifier == Self.identifier)
        #expect(value.name == nil && value.advertisedLocalName == "אביזר")
        #expect(value.advertisedServiceUUIDs == [CBUUID(string: "180D").uuidString])
        #expect(value.rssiDBm == (rssi == 127 ? nil : rssi))
        #expect(value.isConnectableAdvertisement == false)
        let object = try Self.object(value)
        #expect(object["name"] == nil)
        #expect((object["rssiDBm"] == nil) == (rssi == 127))
        #expect(object["isConnectableAdvertisement"] as? Bool == false)
    }

    @Test(arguments: [Double.nan, Double.infinity, -129.0, 128.0, -42.5])
    func invalidNativeRSSIIsNotCoercedToInventedSignal(_ rssi: Double) {
        #expect(throws: (any Error).self) {
            try HanlinAppleBluetoothService.projectAdvertisement(identifier: UUID(), name: nil,
                advertisement: [:], rssi: NSNumber(value: rssi), budget: .standard)
        }
    }

    @Test
    func nativeAdvertisementNameAndServiceCountHaveRealUTF8Bounds() throws {
        #expect(throws: HanlinAppleBluetoothError.responseLimitExceeded) {
            try HanlinAppleBluetoothService.projectAdvertisement(identifier: UUID(),
                name: String(repeating: "א", count: 513), advertisement: [:], rssi: -40, budget: .standard)
        }
        #expect(throws: HanlinAppleBluetoothError.responseLimitExceeded) {
            try HanlinAppleBluetoothService.projectAdvertisement(identifier: UUID(), name: nil,
                advertisement: [CBAdvertisementDataServiceUUIDsKey: Array(repeating: CBUUID(string: "180D"), count: 17)],
                rssi: -40, budget: .standard)
        }
        let missing = try HanlinAppleBluetoothService.projectAdvertisement(identifier: UUID(), name: nil,
            advertisement: [:], rssi: 127, budget: .standard)
        #expect(missing.rssiDBm == nil && missing.isConnectableAdvertisement == nil)
    }

    @Test
    func passiveStaticFactsDoNotCreateManagersOrInferRadioSupport() {
        let facts = HanlinAppleBluetoothService.capabilities()
        let native = CBManager.authorization
        #expect(facts.frameworkAvailable)
        #expect(facts.authorization == HanlinAppleBluetoothService.authorization(native))
        #expect(facts.nativeAuthorizationRawValue == native.rawValue)
        #expect(!facts.managerCreated && !facts.hardwareStateObserved)
        #expect(facts.requiresExplicitAuthorizationRequest && facts.supportedWriteMode == "with_response")
    }

    @Test
    func originalNativeAuthorizationAndManagerEnumProjectionIsExhaustive() {
        let auth: [CBManagerAuthorization] = [.notDetermined, .restricted, .denied, .allowedAlways]
        #expect(auth.map(HanlinAppleBluetoothService.authorization) == [.notDetermined, .restricted, .denied, .allowedAlways])
        let states: [CBManagerState] = [.unknown, .resetting, .unsupported, .unauthorized, .poweredOff, .poweredOn]
        #expect(states.map(HanlinAppleBluetoothService.managerState) == [.unknown, .resetting, .unsupported,
                                                                       .unauthorized, .poweredOff, .poweredOn])
    }

    @Test(arguments: HanlinAppleBluetoothOperation.allCases.filter { $0 != .capabilities })
    func onlyExplicitAuthorizationMayEnterWhenNotDetermined(_ operation: HanlinAppleBluetoothOperation) throws {
        try HanlinAppleBluetoothService.requireAuthorizationEntry(operation: operation, authorization: .allowedAlways)
        if operation == .requestAuthorization {
            try HanlinAppleBluetoothService.requireAuthorizationEntry(operation: operation, authorization: .notDetermined)
        } else {
            #expect(throws: HanlinAppleBluetoothError.authorizationRequired) {
                try HanlinAppleBluetoothService.requireAuthorizationEntry(operation: operation, authorization: .notDetermined)
            }
        }
        for authorization: HanlinAppleBluetoothAuthorization in [.denied, .restricted] {
            #expect(throws: HanlinAppleBluetoothError.authorizationDenied) {
                try HanlinAppleBluetoothService.requireAuthorizationEntry(operation: operation, authorization: authorization)
            }
        }
        for authorization: HanlinAppleBluetoothAuthorization in [.unknown, .unavailable] {
            #expect(throws: HanlinAppleBluetoothError.unsupportedPlatform) {
                try HanlinAppleBluetoothService.requireAuthorizationEntry(operation: operation, authorization: authorization)
            }
        }
    }

    @Test
    func cancellationBeforeEntryDoesNotInvokeHostContextOrNativeManager() async {
        let flag = BluetoothAdmissionFlag()
        let job = Task { @MainActor in
            try await HanlinAppleBluetoothService.execute(Self.request(.requestAuthorization),
                context: .init { flag.touched = true })
        }
        job.cancel()
        do {
            _ = try await job.value
            Issue.record("Cancelled entry unexpectedly completed")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(!flag.touched)
    }

    @Test
    func revokedContextIsRejectedBeforeNativeAuthorizationOrManager() async {
        do {
            _ = try await HanlinAppleBluetoothService.execute(Self.request(.requestAuthorization),
                context: .init { throw BluetoothFixtureError.revoked })
            Issue.record("Revoked original host context unexpectedly entered native work")
        } catch {
            #expect(error is BluetoothFixtureError)
        }
    }

    @Test(arguments: [HanlinAppleBluetoothTermination.cancelled, .timedOut, .contextInvalidated, .disconnected])
    func firstTerminalCauseSurvivesLateNativeWriteAcknowledgement(_ cause: HanlinAppleBluetoothTermination) {
        var state = HanlinAppleBluetoothTerminalState()
        state.submittedWrite()
        state.select(cause)
        state.observedWrite(error: nil)
        #expect(state.termination == cause)
        #expect(state.writeState == .acknowledged && state.writeCallbackObserved)
        #expect(state.nativeError == nil)
    }

    @Test
    func unresolvedAndFailedWritesDoNotClaimAnUnchangedAccessory() {
        var unresolved = HanlinAppleBluetoothTerminalState()
        unresolved.submittedWrite(); unresolved.select(.timedOut)
        #expect(unresolved.writeState == .submittedOutcomeUnknown && !unresolved.writeCallbackObserved)
        let error = HanlinAppleBluetoothNativeError(domain: CBErrorDomain, code: "14")
        var failed = HanlinAppleBluetoothTerminalState()
        failed.submittedWrite(); failed.select(.cancelled); failed.observedWrite(error: error)
        #expect(failed.termination == .cancelled && failed.writeState == .failedOutcomeUnknown)
        #expect(failed.nativeError == error && failed.writeCallbackObserved)
        failed.observedWrite(error: nil)
        #expect(failed.writeState == .failedOutcomeUnknown && failed.nativeError == error)
        var noSubmission = HanlinAppleBluetoothTerminalState()
        noSubmission.observedWrite(error: nil)
        #expect(noSubmission.termination == nil && noSubmission.writeState == .notSubmitted)
    }

    @Test
    func productionContextRevocationRetainsTheFirstOutcomeAndWriteFacts() throws {
        var state = HanlinAppleBluetoothTerminalState()
        state.submittedWrite(); state.select(.timedOut)
        state.contextFailed(.init(domain: "original-host-fixture", code: "7"))
        state.observedWrite(error: nil)
        #expect(state.termination == .timedOut && state.writeState == .acknowledged)
        let original = try Self.receipt(.writeCharacteristic, termination: .timedOut,
            context: .init(domain: "original-host-fixture", code: "7"))
        let redacted = original.redactingReadAfterContextFailure()
        #expect(redacted.termination == original.termination)
        #expect(redacted.writeState == original.writeState && redacted.writeCallbackObserved)
        #expect(redacted.writeByteCount == original.writeByteCount)
        #expect(redacted.nativeMaximumWriteBytes == original.nativeMaximumWriteBytes)
        #expect(redacted.connectionRequested == original.connectionRequested)
        #expect(redacted.disconnectObserved == original.disconnectObserved)
        #expect(redacted.peripheralID == nil && redacted.peripherals.isEmpty &&
                redacted.services.isEmpty && redacted.values.isEmpty)
        #expect(!redacted.automaticRetryAllowed)
        let unchanged = try Self.receipt(.readCharacteristic)
        #expect(unchanged.redactingReadAfterContextFailure() == unchanged)
    }

    @Test
    func exactNativeIntegerErrorCodesRemainStringsAcrossTheOriginalCodec() throws {
        let native = NSError(domain: CBErrorDomain, code: Int.max)
        let value = HanlinAppleBluetoothNativeError(native)
        let object = try Self.object(value)
        #expect(value.code == String(Int.max))
        #expect(object["code"] as? String == String(Int.max))
        #expect(object["code"] as? NSNumber == nil)
    }

    @Test
    func originalDescriptorsExposeSevenBoundedOperationsWithoutGrantFields() throws {
        let entries = HanlinAppleCapabilityCatalog.bluetoothDescriptors
        #expect(entries.map(\.operationID) == HanlinAppleBluetoothOperation.allCases.map(\.operationID))
        #expect(!entries[0].requiresForeground && !entries[0].mayRequestSystemPermission)
        #expect(entries[1].mayRequestSystemPermission && entries[1].sideEffect == "presentUI")
        #expect(entries[5].sideEffect == "write")
        for entry in entries {
            let schema = try entry.requestSchemaObject()
            #expect(schema["additionalProperties"] as? Bool == false)
            let fields = try #require(schema["properties"] as? [String: Any])
            #expect(fields["grant"] == nil && fields["requireCurrent"] == nil &&
                    fields["canPresentUI"] == nil && fields["filePath"] == nil)
        }
    }

    @Test
    func exportActualNativeValuesReceiptContractsSchemasAndOriginalTypeScript() throws {
        guard let output = ProcessInfo.processInfo.environment["HANLIN_BLUETOOTH_OUTPUT"] else {
            throw HanlinAppleBluetoothError.invalidRequest("required_gate_export_directory")
        }
        let root = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = HanlinAppleCapabilityCatalog.bluetoothDescriptors
        var schemas: [String: Any] = [:]
        var valid: [[String: Any]] = []
        for (index, operation) in HanlinAppleBluetoothOperation.allCases.enumerated() {
            let name = operation.rawValue
            schemas[name + "Request"] = try entries[index].requestSchemaObject()
            schemas[name + "Response"] = try JSONSerialization.jsonObject(with: Data(entries[index].responseSchemaJSON.utf8))
            valid.append(["schema": name + "Request", "kind": "requestContract",
                          "value": try Self.object(Self.request(operation))])
            valid.append(["schema": name + "Response",
                          "kind": operation == .capabilities ? "actualStaticNativeFacts" : "receiptContractWithNativeValueProjection",
                          "value": operation == .capabilities
                              ? try Self.object(HanlinAppleBluetoothService.capabilities())
                              : try Self.object(Self.receipt(operation))])
        }
        let written = try Self.object(Self.receipt(.writeCharacteristic))
        let unknown = try Self.object(Self.receipt(.writeCharacteristic, termination: .cancelled,
                                                  writeState: .submittedOutcomeUnknown))
        let failed = try Self.object(Self.receipt(.writeCharacteristic, termination: .nativeFailure,
            writeState: .failedOutcomeUnknown, error: .init(domain: CBErrorDomain, code: String(Int.max))))
        let redacted = try Self.object(Self.receipt(.readCharacteristic,
            context: .init(domain: "original-host-fixture", code: "7")).redactingReadAfterContextFailure())
        let late = try Self.object(Self.receipt(.writeCharacteristic, termination: .cancelled,
            context: .init(domain: "original-host-fixture", code: "7")).redactingReadAfterContextFailure())
        for value in [unknown, failed, late] {
            valid.append(["schema": "write_characteristicResponse", "kind": "receiptContractFixture", "value": value])
        }
        valid.append(["schema": "read_characteristicResponse", "kind": "redactedReceiptContractFixture", "value": redacted])
        var invalid: [[String: Any]] = []
        func bad(_ schema: String, _ value: [String: Any]) { invalid.append(["schema": schema, "value": value]) }
        bad("capabilitiesRequest", ["operation": "capabilities", "grant": true])
        bad("request_authorizationRequest", ["operation": "request_authorization", "canPresentUI": true])
        bad("scanRequest", ["operation": "scan"])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": []])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": ["180D", "180D"]])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": ["invalid"]])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": ["180D"], "timeoutSeconds": 0])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": ["180D"], "timeoutSeconds": 60.1])
        bad("scanRequest", ["operation": "scan", "serviceUUIDs": ["180D"], "maximumResults": 65])
        var wrong = try Self.object(Self.request(.readCharacteristic))
        wrong["maximumValues"] = 1; bad("read_characteristicRequest", wrong)
        wrong = try Self.object(Self.request(.writeCharacteristic))
        wrong.removeValue(forKey: "valueBase64"); bad("write_characteristicRequest", wrong)
        wrong["valueBase64"] = "AB=="; bad("write_characteristicRequest", wrong)
        wrong["valueBase64"] = "%%%="; bad("write_characteristicRequest", wrong)
        wrong["valueBase64"] = ""; wrong["peripheralID"] = "180D"; bad("write_characteristicRequest", wrong)
        wrong = try Self.object(HanlinAppleBluetoothService.capabilities())
        wrong["managerCreated"] = true; bad("capabilitiesResponse", wrong)
        wrong["managerCreated"] = false; wrong["hardwareStateObserved"] = true; bad("capabilitiesResponse", wrong)
        wrong = written; wrong["automaticRetryAllowed"] = true; bad("write_characteristicResponse", wrong)
        wrong = written; wrong["writeCallbackObserved"] = false; bad("write_characteristicResponse", wrong)
        wrong = written; wrong["writeState"] = "submitted_outcome_unknown"; bad("write_characteristicResponse", wrong)
        wrong = unknown; wrong["writeCallbackObserved"] = true; bad("write_characteristicResponse", wrong)
        wrong = unknown; wrong.removeValue(forKey: "writeByteCount"); bad("write_characteristicResponse", wrong)
        wrong = failed; wrong.removeValue(forKey: "nativeError"); bad("write_characteristicResponse", wrong)
        wrong = failed; wrong["nativeError"] = ["domain": CBErrorDomain, "code": Int.max]; bad("write_characteristicResponse", wrong)
        wrong = failed; wrong["nativeError"] = ["domain": CBErrorDomain, "code": "-0"]; bad("write_characteristicResponse", wrong)
        wrong = redacted; wrong["peripheralID"] = Self.identifier; bad("read_characteristicResponse", wrong)
        wrong = try Self.object(Self.receipt(.readCharacteristic))
        wrong["values"] = []; bad("read_characteristicResponse", wrong)
        wrong["writeByteCount"] = 3; bad("read_characteristicResponse", wrong)
        let artifacts: [String: Any] = [
            "operationIDs": entries.map(\.operationID), "schemas": schemas, "valid": valid, "invalid": invalid,
            "nativeCharacteristic": try Self.object(HanlinAppleBluetoothService.projectNativeCharacteristic(Self.nativeCharacteristic())),
            "nativeCapabilities": try Self.object(HanlinAppleBluetoothService.capabilities()),
            "centralOrPeripheralManagerCreated": false, "physicalRadioOperationPerformed": false,
            "negativeTypeScriptAssertions": 10
        ]
        try JSONSerialization.data(withJSONObject: artifacts, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("bluetooth-fixtures.json"))
        try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
            .write(to: root.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try Self.typeScript.write(to: root.appendingPathComponent("bluetooth-acceptance.ts"), atomically: true, encoding: .utf8)
    }

    private static func request(_ operation: HanlinAppleBluetoothOperation) -> HanlinAppleBluetoothRequest {
        switch operation {
        case .capabilities, .requestAuthorization: .init(operation: operation)
        case .scan: .init(operation: operation, serviceUUIDs: ["180D"])
        case .discover: .init(operation: operation, peripheralID: identifier, serviceUUIDs: ["180D"])
        case .readCharacteristic, .observeCharacteristic:
            .init(operation: operation, peripheralID: identifier, serviceUUID: "180D", characteristicUUID: "2A37")
        case .writeCharacteristic:
            .init(operation: operation, peripheralID: identifier, serviceUUID: "180D",
                  characteristicUUID: "2A37", valueBase64: bytes.base64EncodedString())
        }
    }

    private static func nativeCharacteristic() -> CBMutableCharacteristic {
        CBMutableCharacteristic(type: CBUUID(string: "2A37"), properties: [.read, .write, .notify],
                                value: nil, permissions: [.readable, .writeable])
    }

    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: HanlinAppleJSONValueTransport.encodedDTOData(value)) as? [String: Any])
    }

    private static func receipt(_ operation: HanlinAppleBluetoothOperation,
                                termination: HanlinAppleBluetoothTermination = .completed,
                                writeState: HanlinAppleBluetoothWriteState? = nil,
                                error: HanlinAppleBluetoothNativeError? = nil,
                                context: HanlinAppleBluetoothNativeError? = nil) throws -> HanlinAppleBluetoothResult {
        let activePeripheral = ![.capabilities, .requestAuthorization, .scan].contains(operation)
        let writing = operation == .writeCharacteristic
        let state = writeState ?? (writing ? .acknowledged : .notSubmitted)
        let native = CBMutableService(type: CBUUID(string: "180D"), primary: true)
        native.characteristics = [nativeCharacteristic()]
        let service = try HanlinAppleBluetoothService.projectNativeService(native, maximumCharacteristics: 256)
        let advertisement = try HanlinAppleBluetoothService.projectAdvertisement(
            identifier: UUID(uuidString: identifier)!, name: "Fixture",
            advertisement: [CBAdvertisementDataServiceUUIDsKey: [native.uuid],
                            CBAdvertisementDataIsConnectable: NSNumber(value: false)],
            rssi: -42, budget: .standard)
        let value = try HanlinAppleBluetoothService.projectNativeValue(bytes, sequence: 0,
            receivedAt: date, budget: .standard, remainingBytes: 262_144)
        return .init(operation: operation, termination: termination, startedAt: date,
            finishedAt: date.addingTimeInterval(0.5), managerCreated: operation != .requestAuthorization,
            authorization: .allowedAlways, managerState: operation == .requestAuthorization ? nil : .poweredOn,
            peripheralID: activePeripheral ? identifier : nil,
            connectionRequested: activePeripheral, connectionEstablished: activePeripheral,
            disconnectRequested: activePeripheral, disconnectObserved: activePeripheral,
            scanStarted: operation == .scan, scanStopped: operation == .scan,
            notificationEnableRequested: operation == .observeCharacteristic,
            notificationEnabled: operation == .observeCharacteristic,
            notificationDisableRequested: operation == .observeCharacteristic,
            notificationDisableObserved: operation == .observeCharacteristic,
            peripherals: operation == .scan ? [advertisement] : [], services: activePeripheral ? [service] : [],
            values: [.readCharacteristic, .observeCharacteristic].contains(operation) ? [value] : [],
            writeState: state, writeCallbackObserved: state == .acknowledged || state == .failedOutcomeUnknown,
            writeByteCount: writing ? bytes.count : nil, nativeMaximumWriteBytes: writing ? 64 : nil,
            nativeError: error, contextError: context)
    }

    private static let typeScript = """
    import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';
    const cap: HanlinAppleParameters<'bluetooth.capabilities'> = { operation: 'capabilities' };
    const authorize: HanlinAppleParameters<'bluetooth.request_authorization'> = { operation: 'request_authorization' };
    const scan: HanlinAppleParameters<'bluetooth.scan'> = { operation: 'scan', serviceUUIDs: ['180D'], maximumResults: 2 };
    const read: HanlinAppleParameters<'bluetooth.read_characteristic'> = { operation: 'read_characteristic',
      peripheralID: 'B4066CC3-596B-4C58-9BF3-E72F00B9CF3A', serviceUUID: '180D', characteristicUUID: '2A37' };
    const write: HanlinAppleParameters<'bluetooth.write_characteristic'> = { operation: 'write_characteristic',
      peripheralID: read.peripheralID, serviceUUID: read.serviceUUID, characteristicUUID: read.characteristicUUID, valueBase64: '' };
    declare const result: HanlinAppleResult<'bluetooth.write_characteristic'>;
    const retry: false = result.automaticRetryAllowed;
    const state: 'not_submitted' | 'submitted_outcome_unknown' | 'acknowledged' | 'failed_outcome_unknown' = result.writeState;
    const errorCode: string | undefined = result.nativeError?.code;
    // @ts-expect-error: serialized JSON never conveys host authority
    const grant: HanlinAppleParameters<'bluetooth.scan'> = { operation: 'scan', serviceUUIDs: ['180D'], grant: true };
    // @ts-expect-error: a scan requires explicit service filters
    const broad: HanlinAppleParameters<'bluetooth.scan'> = { operation: 'scan' };
    // @ts-expect-error: discovery requires the exact peripheral UUID
    const missing: HanlinAppleParameters<'bluetooth.discover'> = { operation: 'discover', serviceUUIDs: ['180D'] };
    // @ts-expect-error: writing requires explicit immutable bytes
    const payload: HanlinAppleParameters<'bluetooth.write_characteristic'> = { operation: 'write_characteristic', peripheralID: read.peripheralID, serviceUUID: read.serviceUUID, characteristicUUID: read.characteristicUUID };
    // @ts-expect-error: a read operation cannot submit write bytes
    const conflict: HanlinAppleParameters<'bluetooth.read_characteristic'> = { ...read, valueBase64: 'AQ==' };
    // @ts-expect-error: only scanning accepts maximumResults
    const limit: HanlinAppleParameters<'bluetooth.read_characteristic'> = { ...read, maximumResults: 2 };
    // @ts-expect-error: null does not mean default timeout
    const timeout: HanlinAppleParameters<'bluetooth.request_authorization'> = { operation: 'request_authorization', timeoutSeconds: null };
    // @ts-expect-error: omitted timeout is distinct from explicit undefined
    const absent: HanlinAppleParameters<'bluetooth.request_authorization'> = { operation: 'request_authorization', timeoutSeconds: undefined };
    // @ts-expect-error: native error Int is transported as an exact decimal string
    const numeric: number | undefined = result.nativeError?.code;
    // @ts-expect-error: receipts never authorize an automatic retry
    const replay: true = result.automaticRetryAllowed;
    void [cap, authorize, scan, read, write, retry, state, errorCode, grant, broad, missing, payload, conflict, limit, timeout, absent, numeric, replay];
    """
}

@MainActor private final class BluetoothAdmissionFlag { var touched = false }
private enum BluetoothFixtureError: Error { case revoked }
#endif
