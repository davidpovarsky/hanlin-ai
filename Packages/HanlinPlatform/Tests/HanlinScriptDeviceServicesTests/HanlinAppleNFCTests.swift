#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC)
import Foundation
import CoreNFC
import Testing
@testable import HanlinScriptDeviceServices

@MainActor
struct HanlinAppleNFCTests {
    private static let binary = HanlinAppleNFCRecord(
        typeNameFormat: 2, typeBase64: Data("application/octet-stream".utf8).base64EncodedString(),
        identifierBase64: Data([0, 255, 16]).base64EncodedString(),
        payloadBase64: Data([0, 1, 255, 128, 10]).base64EncodedString())
    private static let message = HanlinAppleNFCMessage(records: [binary])

    @Test(arguments: [
        #"{"operation":"capabilities"}"#,
        #"{"operation":"read_ndef"}"#,
        #"{"operation":"read_ndef","timeoutSeconds":0.125,"alertMessage":"סריקת תג"}"#,
        #"{"operation":"write_ndef","message":{"records":[{"typeNameFormat":0,"typeBase64":"","identifierBase64":"","payloadBase64":""}]}}"#
    ])
    func strictWireRoundTripsWithoutSerializedAuthority(_ json: String) throws {
        let request = try HanlinAppleNFCRequest.decode(json)
        let restored = try HanlinAppleNFCRequest.decode(request.encodedJSON())
        #expect(restored == request)
    }

    @Test(arguments: [
        #"{}"#, #"[]"#, #"{"operation":"begin"}"#,
        #"{"operation":"capabilities","timeoutSeconds":1}"#,
        #"{"operation":"read_ndef","canPresentUI":true}"#,
        #"{"operation":"read_ndef","userGesturePresent":true}"#,
        #"{"operation":"read_ndef","grant":"nfc"}"#,
        #"{"operation":"read_ndef","filePath":"/tmp/tag"}"#,
        #"{"operation":"read_ndef","message":{"records":[]}}"#,
        #"{"operation":"read_ndef","timeoutSeconds":null}"#,
        #"{"operation":"read_ndef","timeoutSeconds":true}"#,
        #"{"operation":"read_ndef","alertMessage":null}"#,
        #"{"operation":"write_ndef"}"#,
        #"{"operation":"write_ndef","message":{"records":[]}}"#,
        #"{"operation":"write_ndef","message":{"records":[],"lock":true}}"#,
        #"{"operation":"write_ndef","message":{"records":[{"typeNameFormat":0,"typeBase64":"","identifierBase64":"","payloadBase64":"","writeLock":true}]}}"#,
        #"{"operation":"write_ndef","message":{"records":[{"typeNameFormat":0,"typeBase64":"","identifierBase64":"","payloadBase64":null}]}}"#,
        #"{"operation":"write_ndef","message":{"records":[{"typeNameFormat":0,"typeBase64":"","payloadBase64":""}]}}"#
    ])
    func malformedOrConflictingWireNeverReachesNativeSession(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleNFCRequest.decode(json) }
    }

    @Test(arguments: [Double.nan, Double.infinity, -1.0, 0.0, 60.000_001])
    func nonfiniteOrNativeUnboundedTimeoutIsRejected(_ seconds: Double) {
        #expect(throws: (any Error).self) {
            try HanlinAppleNFCRequest(operation: .readNDEF, timeoutSeconds: seconds).validate()
        }
    }

    @Test(arguments: [0, 1, 2, 3])
    func trustedPolicyCannotEnlargeNativeBounds(_ choice: Int) {
        #expect(throws: (any Error).self) {
            switch choice {
            case 0: _ = try HanlinAppleNFCBudget(maximumWireBytes: 262_145)
            case 1: _ = try HanlinAppleNFCBudget(maximumMessageBytes: 131_073)
            case 2: _ = try HanlinAppleNFCBudget(maximumRecords: 65)
            default: _ = try HanlinAppleNFCBudget(maximumTimeoutSeconds: 60.1)
            }
        }
    }

    @Test(arguments: ["AQ", "AQ==\n", "AB==", "%%%=", "é==="])
    func byteFieldsRequireCanonicalBoundedBase64(_ invalid: String) {
        let record = HanlinAppleNFCRecord(typeNameFormat: 5, typeBase64: "",
                                          identifierBase64: "", payloadBase64: invalid)
        #expect(throws: (any Error).self) { try HanlinAppleNFCMessage(records: [record]).validate() }
    }

    @Test(arguments: [
        HanlinAppleNFCRecord(typeNameFormat: 6, typeBase64: "", identifierBase64: "", payloadBase64: ""),
        .init(typeNameFormat: 7, typeBase64: "", identifierBase64: "", payloadBase64: ""),
        .init(typeNameFormat: 0, typeBase64: "VA==", identifierBase64: "", payloadBase64: ""),
        .init(typeNameFormat: 0, typeBase64: "", identifierBase64: "AQ==", payloadBase64: ""),
        .init(typeNameFormat: 0, typeBase64: "", identifierBase64: "", payloadBase64: "AQ=="),
        .init(typeNameFormat: 1, typeBase64: "", identifierBase64: "", payloadBase64: ""),
        .init(typeNameFormat: 4, typeBase64: "", identifierBase64: "", payloadBase64: ""),
        .init(typeNameFormat: 5, typeBase64: "VA==", identifierBase64: "", payloadBase64: "")
    ])
    func invalidTypeSemanticsDoNotCreateChunkedOrEmptyNativeRecords(_ record: HanlinAppleNFCRecord) {
        #expect(throws: (any Error).self) { try HanlinAppleNFCMessage(records: [record]).validate() }
    }

    @Test(arguments: [0, 1, 2])
    func fieldAggregateAndCountLimitsAreEnforcedBeforeNativeAllocation(_ choice: Int) throws {
        let value: HanlinAppleNFCMessage
        let budget: HanlinAppleNFCBudget
        switch choice {
        case 0:
            value = .init(records: [.init(typeNameFormat: 2,
                typeBase64: Data(repeating: 65, count: 256).base64EncodedString(),
                identifierBase64: "", payloadBase64: "")])
            budget = .standard
        case 1:
            value = .init(records: Array(repeating: Self.binary, count: 65))
            budget = .standard
        default:
            value = Self.message
            budget = try .init(maximumMessageBytes: 20)
        }
        #expect(throws: (any Error).self) { try value.validate(budget: budget) }
    }

    @Test
    func UTF8BudgetPrecedesDataAndMalformedJSONParsing() throws {
        let budget = try HanlinAppleNFCBudget(maximumWireBytes: 8)
        let unicode = String(repeating: "א", count: 5)
        #expect(unicode.count == 5)
        #expect(throws: HanlinAppleNFCError.invalidRequest("wire_byte_budget")) {
            try HanlinAppleNFCRequest.decode(unicode, budget: budget)
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleNFCRequest(operation: .readNDEF, alertMessage: String(repeating: "א", count: 129)).validate()
        }
    }

    @Test(arguments: Array(UInt8(0)...UInt8(5)))
    func actualNativeWritableFormatsPreserveEveryByteAndNativeLength(_ format: UInt8) throws {
        let empty = format == 0
        let type = (1...4).contains(format) ? Data([0x54]) : Data()
        let identifier = empty ? Data() : Data([0, 255, 1])
        let payload = empty ? Data() : Data([0, 255, 128, 4])
        let request = HanlinAppleNFCMessage(records: [.init(typeNameFormat: format,
            typeBase64: type.base64EncodedString(), identifierBase64: identifier.base64EncodedString(),
            payloadBase64: payload.base64EncodedString())])
        let native = try HanlinAppleNFCService.makeNativeMessage(request, budget: .standard)
        let record = try #require(native.records.first)
        #expect(record.typeNameFormat.rawValue == format)
        #expect(record.type == type)
        #expect(record.identifier == identifier)
        #expect(record.payload == payload)
        let projected = try HanlinAppleNFCService.projectNativeMessage(native, budget: .standard)
        #expect(projected.message == request)
        #expect(projected.length == native.length)
        #expect(native.length > type.count + identifier.count + payload.count)
    }

    @Test(arguments: [255, 256])
    func nativeEncodedHeaderSizeIsEnforcedInAdditionToPayloadBytes(_ count: Int) throws {
        let request = HanlinAppleNFCMessage(records: [.init(typeNameFormat: 5, typeBase64: "",
            identifierBase64: "", payloadBase64: Data(repeating: 7, count: count).base64EncodedString())])
        let budget = try HanlinAppleNFCBudget(maximumMessageBytes: count)
        try request.validate(budget: budget)
        #expect(throws: HanlinAppleNFCError.invalidRequest("native_encoded_message_budget")) {
            try HanlinAppleNFCService.makeNativeMessage(request, budget: budget)
        }
        let native = try HanlinAppleNFCService.makeNativeMessage(request, budget: .standard)
        #expect(native.length > count)
    }

    @Test(arguments: [0, 1])
    func actualAppleTextAndURIPayloadsRoundTripThroughSharedProjection(_ choice: Int) throws {
        let record: NFCNDEFPayload
        if choice == 0 {
            record = try #require(NFCNDEFPayload.wellKnownTypeTextPayload(
                string: "שלום NFC", locale: Locale(identifier: "he")))
        } else {
            let url = try #require(URL(string: "https://example.com/nfc?x=1"))
            record = try #require(NFCNDEFPayload.wellKnownTypeURIPayload(url: url))
        }
        let original = NFCNDEFMessage(records: [record])
        let projected = try HanlinAppleNFCService.projectNativeMessage(original, budget: .standard)
        let restored = try HanlinAppleNFCService.makeNativeMessage(projected.message, budget: .standard)
        let rebuilt = try #require(restored.records.first)
        #expect(rebuilt.typeNameFormat == record.typeNameFormat)
        #expect(rebuilt.type == record.type)
        #expect(rebuilt.identifier == record.identifier)
        #expect(rebuilt.payload == record.payload)
        #expect(restored.length == original.length)
    }

    @Test
    func originalNativeReadProjectionRespectsTrustedResponseBudget() throws {
        let native = try HanlinAppleNFCService.makeNativeMessage(Self.message, budget: .standard)
        let budget = try HanlinAppleNFCBudget(maximumMessageBytes: native.length - 1)
        #expect(throws: (any Error).self) {
            try HanlinAppleNFCService.projectNativeMessage(native, budget: budget)
        }
    }

    @Test
    func passiveAvailabilityMatchesOriginalAppleWithoutStartingASession() {
        let value = HanlinAppleNFCService.capabilities()
        #expect(value.platformSupported)
        #expect(value.readingAvailable == NFCNDEFReaderSession.readingAvailable)
        #expect(value.usageDescriptionPresent == HanlinAppleNFCService.usageDescriptionPresent)
        #expect(value.entitlementVerified == false)
        #expect(value.requiredEntitlementFormat == "NDEF")
        #expect(value.requiresVisibleUserPresentation)
    }

    @Test
    func originalHostAuthorityFailurePrecedesNativeUIAndHardwareAccess() async {
        let flag = NFCAdmissionFlag()
        let context = HanlinAppleNFCPresentation { flag.touched = true; throw NFCFixtureError.revoked }
        do {
            _ = try await HanlinAppleNFCService.execute(.init(operation: .readNDEF), presentation: context)
            Issue.record("A revoked original host must not begin native NFC.")
        } catch { #expect(error is NFCFixtureError) }
        #expect(flag.touched)
    }

    @Test
    func invalidMessageIsRejectedBeforeConsultingHostOrHardware() async {
        let flag = NFCAdmissionFlag()
        let context = HanlinAppleNFCPresentation { flag.touched = true }
        do {
            _ = try await HanlinAppleNFCService.execute(.init(operation: .writeNDEF), presentation: context)
            Issue.record("Missing write data must fail before authority or native UI.")
        } catch { #expect(error is HanlinAppleNFCError) }
        #expect(!flag.touched)
    }

    @Test
    func alreadyCancelledCallCannotReachOriginalPresentation() async {
        let flag = NFCAdmissionFlag()
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await HanlinAppleNFCService.execute(.init(operation: .readNDEF),
                    presentation: .init { flag.touched = true })
                return false
            } catch { return error is CancellationError }
        }
        let cancelled = await task.value
        #expect(cancelled)
        #expect(!flag.touched)
    }

    @Test(arguments: HanlinAppleNFCTermination.allCases)
    func firstTerminalCauseSurvivesLateNativeWriteAndContextFailure(_ cause: HanlinAppleNFCTermination) {
        var state = HanlinAppleNFCTerminalState()
        state.submittedWrite()
        state.select(cause)
        state.observedWrite(error: nil)
        state.contextFailed(.init(domain: "original-host-fixture", code: 91))
        state.select(.nativeFailure, error: .init(domain: "late-fixture", code: 92))
        #expect(state.termination == cause)
        #expect(state.writeState == .succeeded)
        #expect(state.writeCallbackObserved)
        #expect(state.contextError?.code == 91)
    }

    @Test
    func unsubmittedOrAlreadyTerminatedCallCannotAcquireAWriteReceipt() {
        var state = HanlinAppleNFCTerminalState()
        state.select(.cancelled)
        state.submittedWrite()
        state.observedWrite(error: nil)
        #expect(state.writeState == .notSubmitted)
        #expect(!state.writeCallbackObserved)
        #expect(state.termination == .cancelled)
    }

    @Test
    func nativeWriteFailureRemainsUnknownAndCannotBeOverwrittenByDuplicateCallback() {
        var state = HanlinAppleNFCTerminalState()
        state.submittedWrite()
        let error = HanlinAppleNFCNativeError(domain: NFCErrorDomain,
            code: NFCReaderError.Code.ndefReaderSessionErrorTagUpdateFailure.rawValue)
        state.observedWrite(error: error)
        state.observedWrite(error: nil)
        #expect(state.writeState == .failedOutcomeUnknown)
        #expect(state.writeCallbackObserved)
        #expect(state.nativeError == error)
        #expect(state.termination == .nativeFailure)
    }

    @Test(arguments: [0, 1, 2])
    func actualReceiptRedactionPreservesEffectsAndFirstCause(_ choice: Int) throws {
        let operation: HanlinAppleNFCOperation = choice == 2 ? .writeNDEF : .readNDEF
        let context: HanlinAppleNFCNativeError? = choice == 0 ? nil : .init(domain: "host-fixture", code: 7)
        let original = try Self.receipt(operation: operation, context: context)
        let value = original.redactingReadAfterContextFailure()
        #expect(value.termination == original.termination)
        #expect(value.writeState == original.writeState)
        #expect(value.writeCallbackObserved == original.writeCallbackObserved)
        #expect(value.startedAt == original.startedAt)
        #expect(value.finishedAt == original.finishedAt)
        #expect(value.contextError == context)
        #expect(!value.automaticRetryAllowed)
        if operation == .readNDEF, context != nil {
            #expect(value.message == nil && value.nativeMessageLength == nil)
            #expect(value.capacityBytes == nil && value.nativeStatusRawValue == nil && value.tagAvailable == nil)
        } else { #expect(value == original) }
    }

    @Test(arguments: [
        NFCReaderError.Code.readerSessionInvalidationErrorUserCanceled,
        .readerSessionInvalidationErrorSessionTimeout,
        .readerSessionInvalidationErrorSystemIsBusy
    ])
    func originalNativeInvalidationCodesKeepCancellationTimeoutAndFailureDistinct(_ code: NFCReaderError.Code) {
        let error = NSError(domain: NFCErrorDomain, code: code.rawValue)
        let actual = HanlinAppleNFCService.terminationForInvalidation(error)
        switch code {
        case .readerSessionInvalidationErrorUserCanceled: #expect(actual == .cancelled)
        case .readerSessionInvalidationErrorSessionTimeout: #expect(actual == .timedOut)
        default: #expect(actual == .nativeFailure)
        }
    }

    @Test
    func concurrentNativeValueConstructionHasNoSharedTagSessionOrPayloadState() async throws {
        let values = try await withThrowingTaskGroup(of: HanlinAppleNFCMessage.self) { group in
            for byte in UInt8(0)..<16 {
                group.addTask {
                    let request = HanlinAppleNFCMessage(records: [.init(typeNameFormat: 5,
                        typeBase64: "", identifierBase64: "", payloadBase64: Data([byte]).base64EncodedString())])
                    let native = try HanlinAppleNFCService.makeNativeMessage(request, budget: .standard)
                    return try HanlinAppleNFCService.projectNativeMessage(native, budget: .standard).message
                }
            }
            var results: [HanlinAppleNFCMessage] = []
            for try await value in group { results.append(value) }
            return results
        }
        #expect(values.count == 16)
        #expect(Set(values.compactMap { $0.records.first?.payloadBase64 }).count == 16)
    }

    @Test
    func originalDescriptorsSeparatePassiveReadInteractiveReadAndExplicitWrite() throws {
        let values = HanlinAppleCapabilityCatalog.nfcDescriptors
        #expect(values.map(\.operationID) == ["nfc.capabilities", "nfc.read_ndef", "nfc.write_ndef"])
        #expect(!values[0].requiresForeground && values[0].requiredEntitlements.isEmpty)
        #expect(values[1].requiresForeground && values[2].requiresForeground)
        #expect(values[1].sideEffect == "presentUI" && values[2].sideEffect == "write")
        #expect(values[2].usageDescriptions == ["NFCReaderUsageDescription"])
        #expect(values[2].requiredEntitlements == ["com.apple.developer.nfc.readersession.formats"])
        let request = try values[1].requestSchemaObject()
        let fields = try #require(request["properties"] as? [String: Any])
        #expect(fields["message"] == nil && fields["canPresentUI"] == nil && fields["grant"] == nil)
    }

    @Test
    func originalCanonicalDTOCodecPreservesFractionalReceiptDatesAndExactBytes() throws {
        let value = try Self.receipt(operation: .readNDEF)
        let object = try Self.object(value)
        let start = try #require(object["startedAt"] as? String)
        let end = try #require(object["finishedAt"] as? String)
        #expect(start.contains(".125") && end.contains(".625"))
        let message = try #require(object["message"] as? [String: Any])
        let records = try #require(message["records"] as? [[String: Any]])
        #expect(records[0]["payloadBase64"] as? String == Self.binary.payloadBase64)
    }

    @Test
    func exportActualNativeNDEFValuesAvailabilitySchemasAndOriginalTypeScript() throws {
        guard let output = ProcessInfo.processInfo.environment["HANLIN_NFC_OUTPUT"] else { return }
        let root = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = HanlinAppleCapabilityCatalog.nfcDescriptors
        let native = try HanlinAppleNFCService.makeNativeMessage(Self.message, budget: .standard)
        let projection = try HanlinAppleNFCService.projectNativeMessage(native, budget: .standard)
        let capabilities = try Self.object(HanlinAppleNFCService.capabilities())
        let readRequest = try Self.object(HanlinAppleNFCRequest(operation: .readNDEF))
        let writeRequest = try Self.object(HanlinAppleNFCRequest(operation: .writeNDEF, message: projection.message))
        let read = try Self.object(Self.receipt(operation: .readNDEF))
        let written = try Self.object(Self.receipt(operation: .writeNDEF))
        let unknown = try Self.object(Self.receipt(operation: .writeNDEF, termination: .cancelled,
                                                  writeState: .submittedOutcomeUnknown))
        let failed = try Self.object(Self.receipt(operation: .writeNDEF, termination: .nativeFailure,
            writeState: .failedOutcomeUnknown, error: .init(domain: NFCErrorDomain, code: 401)))
        let revokedRead = try Self.object(Self.receipt(operation: .readNDEF,
            context: .init(domain: "host-fixture", code: 7)).redactingReadAfterContextFailure())
        let lateWrite = try Self.object(Self.receipt(operation: .writeNDEF, termination: .cancelled,
            context: .init(domain: "host-fixture", code: 7)))
        var schemas: [String: Any] = [:]
        for (index, name) in ["capabilities", "read", "write"].enumerated() {
            schemas[name + "Request"] = try entries[index].requestSchemaObject()
            schemas[name + "Response"] = try JSONSerialization.jsonObject(with: Data(entries[index].responseSchemaJSON.utf8))
        }
        let valid: [[String: Any]] = [
            ["schema": "capabilitiesRequest", "kind": "requestContract", "value": ["operation": "capabilities"]],
            ["schema": "capabilitiesResponse", "kind": "actualNativeCapabilities", "value": capabilities],
            ["schema": "readRequest", "kind": "requestContract", "value": readRequest],
            ["schema": "writeRequest", "kind": "actualNativeNDEFProjection", "value": writeRequest],
            ["schema": "readResponse", "kind": "receiptContractFixtureWithNativePayload", "value": read],
            ["schema": "writeResponse", "kind": "receiptContractFixture", "value": written],
            ["schema": "writeResponse", "kind": "receiptContractFixture", "value": unknown],
            ["schema": "writeResponse", "kind": "receiptContractFixture", "value": failed],
            ["schema": "readResponse", "kind": "redactedReceiptContractFixture", "value": revokedRead],
            ["schema": "writeResponse", "kind": "lateReceiptContractFixture", "value": lateWrite]
        ]
        var invalid: [[String: Any]] = []
        func bad(_ schema: String, _ value: [String: Any]) { invalid.append(["schema": schema, "value": value]) }
        bad("capabilitiesRequest", ["operation": "capabilities", "canPresentUI": true])
        bad("readRequest", ["operation": "write_ndef"])
        bad("readRequest", ["operation": "read_ndef", "message": ["records": []]])
        bad("readRequest", ["operation": "read_ndef", "timeoutSeconds": 0])
        bad("readRequest", ["operation": "read_ndef", "timeoutSeconds": 60.1])
        bad("readRequest", ["operation": "read_ndef", "timeoutSeconds": NSNull()])
        bad("readRequest", ["operation": "read_ndef", "userGesturePresent": true])
        bad("writeRequest", ["operation": "write_ndef"])
        bad("writeRequest", ["operation": "write_ndef", "message": ["records": []]])
        var record = try Self.object(Self.binary)
        func badRecord(_ value: [String: Any]) {
            bad("writeRequest", ["operation": "write_ndef", "message": ["records": [value]]])
        }
        record["typeNameFormat"] = 6; badRecord(record)
        record = try Self.object(Self.binary); record["payloadBase64"] = "AB=="; badRecord(record)
        record["payloadBase64"] = "%%%="; badRecord(record)
        record = try Self.object(Self.binary); record["filePath"] = "/tmp/tag"; badRecord(record)
        record = try Self.object(Self.binary); record["typeNameFormat"] = 0; badRecord(record)
        record = try Self.object(Self.binary); record["typeNameFormat"] = 5; badRecord(record)
        var wrong = capabilities; wrong["entitlementVerified"] = true; bad("capabilitiesResponse", wrong)
        wrong = written; wrong["automaticRetryAllowed"] = true; bad("writeResponse", wrong)
        wrong = written; wrong["writeCallbackObserved"] = false; bad("writeResponse", wrong)
        wrong = written; wrong["writeState"] = "submitted_outcome_unknown"; bad("writeResponse", wrong)
        wrong = unknown; wrong["writeCallbackObserved"] = true; bad("writeResponse", wrong)
        wrong = failed; wrong.removeValue(forKey: "nativeError"); bad("writeResponse", wrong)
        wrong = read; wrong.removeValue(forKey: "message"); bad("readResponse", wrong)
        wrong = revokedRead; wrong["message"] = read["message"]; bad("readResponse", wrong)
        wrong = read; wrong["writeState"] = "succeeded"; wrong["writeCallbackObserved"] = true; bad("readResponse", wrong)
        wrong = written; wrong["message"] = read["message"]; bad("writeResponse", wrong)
        let fixtures: [String: Any] = [
            "operationIDs": entries.map(\.operationID), "schemas": schemas, "valid": valid, "invalid": invalid,
            "nativeMessage": try Self.object(projection.message), "nativeMessageLength": projection.length,
            "nativeCapabilities": capabilities, "physicalTagSessionStarted": false,
            "physicalTagReadOrWritten": false, "negativeTypeScriptAssertions": 8
        ]
        try JSONSerialization.data(withJSONObject: fixtures, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("nfc-fixtures.json"))
        try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: entries)
            .write(to: root.appendingPathComponent("HanlinAppleCapabilities.d.ts"), atomically: true, encoding: .utf8)
        try Self.typeScript.write(to: root.appendingPathComponent("nfc-acceptance.ts"), atomically: true, encoding: .utf8)
    }

    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: HanlinAppleJSONValueTransport.encodedDTOData(value)) as? [String: Any])
    }

    private static func receipt(operation: HanlinAppleNFCOperation,
                                termination: HanlinAppleNFCTermination = .completed,
                                writeState: HanlinAppleNFCWriteState? = nil,
                                error: HanlinAppleNFCNativeError? = nil,
                                context: HanlinAppleNFCNativeError? = nil) throws -> HanlinAppleNFCResult {
        let state = writeState ?? (operation == .writeNDEF ? .succeeded : .notSubmitted)
        return .init(operation: operation, termination: termination,
            startedAt: Date(timeIntervalSince1970: 1_796_390_000.125),
            finishedAt: Date(timeIntervalSince1970: 1_796_390_000.625),
            sessionBegan: true, sessionBecameActive: true, nativeInvalidationObserved: true,
            writeState: state, writeCallbackObserved: state == .succeeded || state == .failedOutcomeUnknown,
            nativeStatusRawValue: NFCNDEFStatus.readWrite.rawValue, capacityBytes: 4096, tagAvailable: true,
            message: operation == .readNDEF ? Self.message : nil,
            nativeMessageLength: try HanlinAppleNFCService.makeNativeMessage(Self.message, budget: .standard).length,
            nativeError: error, contextError: context)
    }

    private static let typeScript = """
    import type { HanlinAppleParameters, HanlinAppleResult } from './HanlinAppleCapabilities.js';
    const cap: HanlinAppleParameters<'nfc.capabilities'> = { operation: 'capabilities' };
    const read: HanlinAppleParameters<'nfc.read_ndef'> = { operation: 'read_ndef', timeoutSeconds: 30 };
    const write: HanlinAppleParameters<'nfc.write_ndef'> = { operation: 'write_ndef',
      message: { records: [{ typeNameFormat: 5, typeBase64: '', identifierBase64: '', payloadBase64: 'AQ==' }] } };
    declare const result: HanlinAppleResult<'nfc.write_ndef'>;
    declare const readResult: HanlinAppleResult<'nfc.read_ndef'>;
    const retry: false = result.automaticRetryAllowed;
    const state: 'not_submitted' | 'submitted_outcome_unknown' | 'succeeded' | 'failed_outcome_unknown' = result.writeState;
    // @ts-expect-error: request JSON cannot convey presentation authority
    const authority: HanlinAppleParameters<'nfc.read_ndef'> = { operation: 'read_ndef', canPresentUI: true };
    // @ts-expect-error: chunk-continuation TNF is not a writable standalone record
    const chunk: HanlinAppleParameters<'nfc.write_ndef'> = { operation: 'write_ndef', message: { records: [{ typeNameFormat: 6, typeBase64: '', identifierBase64: '', payloadBase64: '' }] } };
    // @ts-expect-error: reading cannot silently submit a write message
    const conflict: HanlinAppleParameters<'nfc.read_ndef'> = { operation: 'read_ndef', message: { records: [] } };
    // @ts-expect-error: a write operation requires its immutable message
    const missing: HanlinAppleParameters<'nfc.write_ndef'> = { operation: 'write_ndef' };
    // @ts-expect-error: null is not a default timeout
    const timeout: HanlinAppleParameters<'nfc.read_ndef'> = { operation: 'read_ndef', timeoutSeconds: null };
    // @ts-expect-error: no native receipt authorizes an automatic retry
    const replay: true = result.automaticRetryAllowed;
    // @ts-expect-error: revoked/interrupted read results do not always contain a message
    const content: object = readResult.message;
    // @ts-expect-error: explicit undefined is not an omitted optional field
    const absent: HanlinAppleParameters<'nfc.read_ndef'> = { operation: 'read_ndef', alertMessage: undefined };
    void [cap, read, write, retry, state, authority, chunk, conflict, missing, timeout, replay, content, absent];
    """
}

@MainActor private final class NFCAdmissionFlag { var touched = false }
private enum NFCFixtureError: Error { case revoked }
#endif
