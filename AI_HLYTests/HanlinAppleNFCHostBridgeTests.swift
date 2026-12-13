import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices
import Testing
@testable import AI_Hanlin

/// Tests the original App binding and receipt disclosure, not a native NFC tag.
/// Any test that reaches registered-operation admission requires the actual
/// central catalog entry; there is no test-only descriptor injection.
@MainActor
@Suite("NFC original Host binding and receipt preservation")
struct HanlinAppleNFCHostBridgeTests {
    private static let message = HanlinAppleNFCMessage(records: [
        .init(typeNameFormat: 5, typeBase64: "", identifierBase64: "", payloadBase64: "AAH/gA==")
    ])

    private func context(operations: Set<String>? = nil, allowsAppleAPI: Bool = true,
                         canPresentUI: Bool = true) throws -> HanlinHostCallContext {
        let original = HanlinHostCallContext.forMiniApp(
            appID: try HanlinAppID(validating: "nfc-host-tests-" + UUID().uuidString.lowercased()),
            origin: .system, capabilities: ["nfc"], canPresentUI: canPresentUI)
        return .init(subject: original.subject, origin: original.origin, appID: original.appID,
            installedPackageID: original.installedPackageID, appSessionID: original.appSessionID,
            runtimeSessionID: original.runtimeSessionID, effectiveCapabilities: original.effectiveCapabilities,
            storageScope: original.storageScope, runtimeWorkspaceIdentifier: original.runtimeWorkspaceIdentifier,
            userGesturePresent: original.userGesturePresent, canPresentUI: original.canPresentUI,
            allowsAppleAPI: allowsAppleAPI, appleOperationIDs: operations)
    }

    private func requireCatalog(_ operation: HanlinAppleNFCOperation) throws {
        _ = try #require(HanlinAppleCapabilityCatalog.descriptor(for: operation.operationID),
            "Run the original App integration gate after the authorized original global NFC registration.")
    }

    @Test(arguments: HanlinAppleNFCOperation.allCases)
    func knownOperationInjectionUsesTheOriginalNativeRequest(_ operation: HanlinAppleNFCOperation) throws {
        let request = HanlinAppleNFCRequest(operation: operation,
            message: operation == .writeNDEF ? Self.message : nil)
        var object = try #require(JSONSerialization.jsonObject(with: Data(request.encodedJSON().utf8)) as? [String: Any])
        object.removeValue(forKey: "operation")
        let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        let bound = try HanlinSystemServicesBroker.nfcRequest(operationID: operation.operationID,
            parametersJSON: json, inputCount: 0)
        #expect(bound == request)
        #expect(try HanlinSystemServicesBroker.nfcRequest(operationID: operation.operationID,
            parametersJSON: request.encodedJSON(), inputCount: 0) == request)
    }

    @Test(arguments: ["nfc", "NFC.read_ndef", "nfc.read_ndef.extra", "nfc.write_lock", "nfc.read_ndef "])
    func unknownOperationCannotReachNativeAdmission(_ operation: String) {
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: operation, parametersJSON: "{}", inputCount: 0)
        }
    }

    @Test(arguments: [-1, 1, 2])
    func resourceInputsAreNeverConsumedOrConvertedToTagData(_ count: Int) {
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.read_ndef",
                parametersJSON: "{}", inputCount: count)
        }
    }

    @Test(arguments: [
        #"{"operation":"write_ndef"}"#, #"{"operation":null}"#,
        #"{"operation":true}"#, #"{"operation":"read_ndef "}"#
    ])
    func suppliedOperationMustMatchExactly(_ json: String) {
        #expect(throws: HanlinHostServiceError.self) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.read_ndef",
                parametersJSON: json, inputCount: 0)
        }
    }

    @Test(arguments: ["canPresentUI", "userGesturePresent", "grant", "appSessionID", "presentation", "filePath"])
    func nativeStrictDecoderRejectsSerializedAuthorityAfterHostInjection(_ field: String) throws {
        let json = String(decoding: try JSONSerialization.data(withJSONObject: [field: "untrusted"]), as: UTF8.self)
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.read_ndef",
                parametersJSON: json, inputCount: 0)
        }
    }

    @Test(arguments: ["[]", "null", "true", #""value""#, "{"])
    func hostEnvelopeMustBeARealBoundedObject(_ json: String) {
        #expect(throws: (any Error).self) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.capabilities",
                parametersJSON: json, inputCount: 0)
        }
    }

    @Test func exactWireLimitAndMultibyteOverflowUseTheOriginalPreparseBound() throws {
        let limit = HanlinAppleNFCBudget.standard.maximumWireBytes
        let exact = "{}" + String(repeating: " ", count: limit - 2)
        #expect(exact.utf8.count == limit)
        let request = try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.capabilities",
            parametersJSON: exact, inputCount: 0)
        #expect(request.operation == .capabilities)
        let overflow = String(repeating: "א", count: limit / 2 + 1)
        #expect(overflow.count < limit && overflow.utf8.count > limit)
        #expect(throws: HanlinAppleNFCError.invalidRequest("wire_byte_budget")) {
            try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.read_ndef",
                parametersJSON: overflow, inputCount: 0)
        }
    }

    @Test func writeBindingPreservesOriginalBinaryFieldsWithoutCreatingAReader() throws {
        let native = HanlinAppleNFCRequest(operation: .writeNDEF, timeoutSeconds: 0.125,
            alertMessage: "שלום", message: Self.message)
        let result = try HanlinSystemServicesBroker.nfcRequest(operationID: "nfc.write_ndef",
            parametersJSON: native.encodedJSON(), inputCount: 0)
        #expect(result == native && result.message?.records.first?.payloadBase64 == "AAH/gA==")
    }

    @Test(arguments: [false, true])
    func originalApplePolicyRejectsAnExcludedOperationBeforeNativeConstruction(_ allowsAPI: Bool) throws {
        let owner = try context(operations: ["nfc.capabilities"], allowsAppleAPI: allowsAPI)
        do {
            try HanlinSystemServicesBroker().requireNFCAuthority(operation: .readNDEF, context: owner)
            Issue.record("Expected capabilityNotGranted for nfc.read_ndef")
        } catch HanlinHostServiceError.capabilityNotGranted(let operationID) {
            #expect(operationID == "nfc.read_ndef")
        } catch {
            Issue.record("Expected capabilityNotGranted for nfc.read_ndef, received: \(error)")
        }
        #expect(!owner.userGesturePresent)
    }

    @Test(arguments: [HanlinAppleNFCOperation.readNDEF, .writeNDEF])
    func originalHeadlessContextCannotEnterNativePresentation(_ operation: HanlinAppleNFCOperation) async throws {
        try requireCatalog(operation)
        var currentChecks = 0
        let presentation = HanlinAppleNFCPresentation(requireCurrent: { currentChecks += 1 })
        let owner = try context(canPresentUI: false)
        let request = HanlinAppleNFCRequest(operation: operation,
            message: operation == .writeNDEF ? Self.message : nil)
        await #expect(throws: HanlinHostServiceError.self) {
            try await HanlinSystemServicesBroker().executeNFC(request, presentation: presentation, context: owner)
        }
        #expect(currentChecks == 0 && !owner.canPresentUI && !owner.userGesturePresent)
    }

    @Test(arguments: HanlinAppleNFCWriteState.allTestCases)
    func lateRevocationRetainsEveryNativeWriteObservation(_ state: HanlinAppleNFCWriteState) throws {
        let original = Self.receipt(operation: .writeNDEF, state: state)
        let error = NSError(domain: "NFC-host-revocation-fixture", code: 19)
        let projected = HanlinSystemServicesBroker.nfcReceipt(original, afterContextFailure: error)
        #expect(projected.termination == original.termination && projected.writeState == state)
        #expect(projected.writeCallbackObserved == original.writeCallbackObserved)
        #expect(projected.nativeError == original.nativeError && projected.nativeInvalidationError == original.nativeInvalidationError)
        #expect(projected.startedAt == original.startedAt && projected.finishedAt == original.finishedAt)
        #expect(projected.sessionBegan == original.sessionBegan && projected.sessionBecameActive == original.sessionBecameActive)
        #expect(projected.nativeInvalidationObserved == original.nativeInvalidationObserved)
        #expect(projected.nativeMessageLength == original.nativeMessageLength && projected.capacityBytes == original.capacityBytes)
        #expect(projected.contextError == .init(domain: error.domain, code: error.code))
        #expect(!projected.automaticRetryAllowed)
    }

    @Test func lateReadRevocationRedactsAllPayloadAndTagMetadataButKeepsFirstCause() throws {
        let original = Self.receipt(operation: .readNDEF, state: .notSubmitted)
        let result = HanlinSystemServicesBroker.nfcReceipt(original,
            afterContextFailure: NSError(domain: "NFC-host-revocation-fixture", code: 20))
        #expect(result.message == nil && result.nativeMessageLength == nil && result.capacityBytes == nil)
        #expect(result.nativeStatusRawValue == nil && result.tagAvailable == nil)
        #expect(result.termination == original.termination && result.startedAt == original.startedAt)
        #expect(result.nativeError == original.nativeError && result.nativeInvalidationError == original.nativeInvalidationError)
        let wire = String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        #expect(!wire.contains("payloadBase64") && !wire.contains("capacityBytes"))
    }

    @Test func aSecondContextFailureDoesNotReplaceTheFirstObservedError() {
        let first = HanlinSystemServicesBroker.nfcReceipt(Self.receipt(operation: .writeNDEF, state: .succeeded),
            afterContextFailure: NSError(domain: "first-host-fixture", code: 1))
        let second = HanlinSystemServicesBroker.nfcReceipt(first,
            afterContextFailure: NSError(domain: "later-host-fixture", code: 2))
        #expect(first == second)
    }

    @Test func passiveHostDiscoveryMatchesOriginalNativeAvailabilityWithoutUI() throws {
        try requireCatalog(.capabilities)
        let owner = try context(operations: ["nfc.capabilities"], canPresentUI: false)
        let actual = try HanlinSystemServicesBroker().nfcCapabilities(context: owner)
        #expect(actual == HanlinAppleNFCService.capabilities())
        #expect(!actual.entitlementVerified && !owner.canPresentUI && !owner.userGesturePresent)
    }

    private static func receipt(operation: HanlinAppleNFCOperation,
                                state: HanlinAppleNFCWriteState) -> HanlinAppleNFCResult {
        .init(operation: operation, termination: .cancelled,
            startedAt: Date(timeIntervalSinceReferenceDate: 12.125),
            finishedAt: Date(timeIntervalSinceReferenceDate: 13.625),
            sessionBegan: true, sessionBecameActive: true, nativeInvalidationObserved: true,
            writeState: state, writeCallbackObserved: state == .succeeded || state == .failedOutcomeUnknown,
            nativeStatusRawValue: 2, capacityBytes: 512, tagAvailable: true,
            message: operation == .readNDEF ? Self.message : nil, nativeMessageLength: 16,
            nativeError: state == .failedOutcomeUnknown ? .init(domain: "NFC-receipt-fixture", code: 401) : nil,
            nativeInvalidationError: .init(domain: "NFC-receipt-fixture", code: 200))
    }
}

private extension HanlinAppleNFCWriteState {
    static let allTestCases: [Self] = [.notSubmitted, .submittedOutcomeUnknown, .succeeded, .failedOutcomeUnknown]
}
