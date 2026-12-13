import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original screen request processing admission", .serialized)
struct HanlinAppleScreenCaptureInputAdmissionTests {
    private var sessionID: UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
    }

    private func budget(wire: Int = 4_096, string: Int = 64,
                        total: Int = 256, elements: Int = 8) -> HanlinAppleScreenCaptureInputBudget {
        .init(maximumRequestJSONBytes: wire, maximumStringUTF8Bytes: string,
              maximumTotalStringUTF8Bytes: total, maximumCollectionCount: elements)
    }

    private func expectScreenError(_ reason: String, _ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected screen capture rejection: \(reason)")
        } catch let error as HanlinAppleDeviceServiceError {
            guard case .invalidRequest(let message) = error else {
                Issue.record("Unexpected native error: \(error)"); return
            }
            #expect(message == "screen_capture_" + reason)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    private func decodingFailure(_ body: () throws -> Void) -> String {
        do {
            try body()
            Issue.record("Expected original JSONDecoder failure")
            return "unexpected_success"
        } catch DecodingError.typeMismatch(let type, let context) {
            return "typeMismatch:\(String(reflecting: type)):" + context.codingPath.map(\.stringValue).joined(separator: "/")
        } catch DecodingError.valueNotFound(let type, let context) {
            return "valueNotFound:\(String(reflecting: type)):" + context.codingPath.map(\.stringValue).joined(separator: "/")
        } catch DecodingError.keyNotFound(let key, let context) {
            return "keyNotFound:\(key.stringValue):" + context.codingPath.map(\.stringValue).joined(separator: "/")
        } catch DecodingError.dataCorrupted(let context) {
            return "dataCorrupted:" + context.codingPath.map(\.stringValue).joined(separator: "/")
        } catch {
            Issue.record("Expected original decoding error, received \(error)")
            return "unexpected_error"
        }
    }

    @Test(arguments: 0..<8)
    func invalidPoliciesPrecedeParsingAndTypedEncoding(_ index: Int) {
        var values = [4_096, 64, 256, 8]
        values[index / 2] = index.isMultiple(of: 2) ? 0 : -1
        let policy = budget(wire: values[0], string: values[1], total: values[2], elements: values[3])
        expectScreenError("invalid_input_budget") {
            _ = try HanlinScreenCaptureRequest.decode("{", inputBudget: policy)
        }
        expectScreenError("invalid_input_budget") {
            try HanlinScreenCaptureRequest(operation: .capabilities).validate(inputBudget: policy)
        }
    }

    @Test
    func publicWireCountBoundaryIsExactAndOverflowSafe() throws {
        let policy = budget(wire: 8)
        try policy.validateWireByteCount(0)
        try policy.validateWireByteCount(8)
        expectScreenError("input_json_byte_limit") { try policy.validateWireByteCount(-1) }
        expectScreenError("input_json_byte_limit") { try policy.validateWireByteCount(9) }
        try budget(wire: Int.max).validateWireByteCount(Int.max)
    }

    @Test(arguments: ["{broken", "é{", "🎬{"])
    func rawUTF8AdmissionPrecedesOriginalMalformedJSON(_ json: String) {
        expectScreenError("input_json_byte_limit") {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget(wire: json.utf8.count - 1))
        }
        var original: NSError?
        do {
            _ = try JSONSerialization.jsonObject(with: Data(json.utf8))
            Issue.record("Expected malformed Foundation JSON")
        } catch { original = error as NSError }
        do {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget(wire: json.utf8.count))
            Issue.record("Expected unchanged Foundation JSON failure")
        } catch {
            let actual = error as NSError
            #expect(actual.domain == original?.domain && actual.code == original?.code)
        }
    }

    @Test
    func exactRawUTF8AndEscapedWireBytesPreserveValues() throws {
        let json = #"{"operation":"start_recording","sessionID":"00000000-0000-0000-0000-000000000001","typeIdentifier":"תמונה/🎬","videoCodec":"\u05D0"}"#
        #expect(json.utf8.count > json.count)
        let exact = budget(wire: json.utf8.count, string: 128)
        let request = try HanlinScreenCaptureRequest.decode(json, inputBudget: exact)
        #expect(request.typeIdentifier == "תמונה/🎬" && request.videoCodec == "א")
        #expect(request.sessionID == sessionID)
        expectScreenError("input_json_byte_limit") {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget(wire: json.utf8.count - 1, string: 128))
        }
    }

    @Test(arguments: ["previousFrameSHA256", "recognitionLanguages", "typeIdentifier", "videoCodec"])
    func eachFreeFormStringIsBoundBeforeOriginalTypedEncoding(_ field: String) throws {
        var request = HanlinScreenCaptureRequest(operation: .startRecording, sessionID: sessionID)
        let value = field == "previousFrameSHA256" ? String(repeating: "a", count: 64) : "éé"
        switch field {
        case "previousFrameSHA256": request.operation = .captureFrame; request.previousFrameSHA256 = value
        case "recognitionLanguages": request.operation = .recognizeText; request.recognitionLanguages = [value]
        case "typeIdentifier": request.typeIdentifier = value
        default: request.videoCodec = value
        }
        let bytes = try JSONEncoder().encode(request)
        let json = String(decoding: bytes, as: UTF8.self)
        let below = budget(string: value.utf8.count - 1)
        expectScreenError("input_string_utf8_byte_limit") { try request.validate(inputBudget: below) }
        expectScreenError("input_string_utf8_byte_limit") {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: below)
        }
        let exact = budget(string: value.utf8.count)
        try request.validate(inputBudget: exact)
        _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: exact)
    }

    @Test
    func aggregateUTF8ChargesSeparateFieldsAndRepeatedOccurrences() throws {
        var recording = HanlinScreenCaptureRequest(operation: .startRecording, sessionID: sessionID)
        recording.typeIdentifier = "é"; recording.videoCodec = "é"
        try recording.validate(inputBudget: budget(string: 2, total: 4))
        expectScreenError("input_total_string_utf8_byte_limit") {
            try recording.validate(inputBudget: budget(string: 2, total: 3))
        }
        let raw = String(decoding: try JSONEncoder().encode(recording), as: UTF8.self)
        expectScreenError("input_total_string_utf8_byte_limit") {
            _ = try HanlinScreenCaptureRequest.decode(raw, inputBudget: budget(string: 2, total: 3))
        }
        var recognition = HanlinScreenCaptureRequest(operation: .recognizeText, sessionID: sessionID)
        recognition.recognitionLanguages = ["aa", "bb", "cc"]
        try recognition.validate(inputBudget: budget(string: 2, total: 6))
        expectScreenError("input_total_string_utf8_byte_limit") {
            try recognition.validate(inputBudget: budget(string: 2, total: 5))
        }
        recognition.recognitionLanguages = ["aa", "aa"]
        expectScreenError("input_total_string_utf8_byte_limit") {
            try recognition.validate(inputBudget: budget(string: 2, total: 3))
        }
        expectScreenError("nonempty_recognition_languages_required") {
            try recognition.validate(inputBudget: budget(string: 2, total: 4))
        }
    }

    @Test(arguments: 0..<3)
    func typedCollectionCountPrecedesSetAndEmptyStringWork(_ index: Int) throws {
        let languages = [["a", "a", "a"], ["", "", ""], ["he", "en", "fr"]][index]
        var request = HanlinScreenCaptureRequest(operation: .recognizeText, sessionID: sessionID)
        request.recognitionLanguages = languages
        expectScreenError("input_collection_limit") { try request.validate(inputBudget: budget(elements: 2)) }
        if index == 2 {
            try request.validate(inputBudget: budget(elements: 3))
        } else {
            expectScreenError("nonempty_recognition_languages_required") {
                try request.validate(inputBudget: budget(elements: 3))
            }
        }
    }

    @Test(arguments: ["[1,2,3]", #"[ "en", null, {} ]"#, "[[],[],[]]"])
    func oversizedRawArraysFailBeforeTypedElementDecoding(_ array: String) {
        let json = #"{"operation":"recognize_text","sessionID":"00000000-0000-0000-0000-000000000001","recognitionLanguages":\#(array)}"#
        expectScreenError("input_collection_limit") {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget(elements: 2))
        }
        let expected = decodingFailure { _ = try JSONDecoder().decode(HanlinScreenCaptureRequest.self, from: Data(json.utf8)) }
        let actual = decodingFailure { _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget(elements: 3)) }
        #expect(actual == expected)
    }

    @Test(arguments: ["true", "1", #""en""#, "{}", "[1]", "[null]", #"["en",false]"#])
    func withinBudgetMalformedLanguageShapesKeepOriginalDecoderErrors(_ value: String) {
        let json = #"{"operation":"recognize_text","sessionID":"00000000-0000-0000-0000-000000000001","recognitionLanguages":\#(value)}"#
        let expected = decodingFailure { _ = try JSONDecoder().decode(HanlinScreenCaptureRequest.self, from: Data(json.utf8)) }
        let actual = decodingFailure { _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget()) }
        #expect(actual == expected)
    }

    @Test(arguments: ["inputBudget", "maximumCollectionCount"])
    func jsonCannotGrantOrExpandProcessingPolicy(_ key: String) {
        let json = #"{"operation":"capabilities","\#(key)":1}"#
        expectScreenError("unknown_null_or_inapplicable_field") {
            _ = try HanlinScreenCaptureRequest.decode(json, inputBudget: budget())
        }
    }

    @Test
    func typedValidationDoesNotInventARawWireEstimate() throws {
        var request = HanlinScreenCaptureRequest(operation: .startRecording, sessionID: sessionID)
        request.typeIdentifier = "/🎬"
        let tinyWire = budget(wire: 1)
        try request.validate(inputBudget: tinyWire)
        let raw = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        expectScreenError("input_json_byte_limit") {
            _ = try HanlinScreenCaptureRequest.decode(raw, inputBudget: tinyWire)
        }
    }

    @Test
    func trustedPolicyControlsWorkWithoutInventingLanguageSupport() throws {
        let names = (0..<65).map { "language-\($0)" }
        var request = HanlinScreenCaptureRequest(operation: .recognizeText, sessionID: sessionID)
        request.recognitionLanguages = names
        try request.validate()
        expectScreenError("input_collection_limit") {
            try request.validate(inputBudget: budget(total: 1_024, elements: 64))
        }
        try request.validate(inputBudget: budget(total: 1_024, elements: 65))
        #expect(request.recognitionLanguages == names)
        // These are request-only values; no claim that a native OCR model
        // supports these fixture language identifiers is made.
    }

    @Test
    func remainingAccountingCannotOverflowOrAcceptNegativeCharges() throws {
        let unlimitedInt = budget(wire: Int.max, string: Int.max, total: Int.max, elements: Int.max)
        var ledger = try HanlinAppleScreenCaptureInputAdmission(budget: unlimitedInt)
        try ledger.chargeStringByteCount(Int.max)
        #expect(ledger.remainingStringUTF8Bytes == 0)
        try ledger.chargeStringByteCount(0)
        expectScreenError("input_total_string_utf8_byte_limit") { try ledger.chargeStringByteCount(1) }
        expectScreenError("input_string_utf8_byte_limit") { try ledger.chargeStringByteCount(-1) }
        try ledger.validateCollectionCount(Int.max)
        expectScreenError("input_collection_limit") { try ledger.validateCollectionCount(-1) }
    }

    #if canImport(CoreMedia) && canImport(CoreImage) && canImport(ImageIO) && canImport(Darwin)
    private typealias MicrophoneGrant = @MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease

    @MainActor
    private func expectScreenErrorAsync(_ reason: String, _ body: @MainActor () async throws -> Void) async {
        do {
            try await body()
            Issue.record("Expected screen capture rejection: \(reason)")
        } catch let error as HanlinAppleDeviceServiceError {
            guard case .invalidRequest(let message) = error else {
                Issue.record("Unexpected native error: \(error)"); return
            }
            #expect(message == "screen_capture_" + reason)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test @MainActor
    func originalAndInjectedFunctionReferencesRemainAvailable() throws {
        let originalDecode: (String) throws -> HanlinScreenCaptureRequest = HanlinScreenCaptureRequest.decode
        let injectedDecode: (String, HanlinAppleScreenCaptureInputBudget) throws -> HanlinScreenCaptureRequest =
            HanlinScreenCaptureRequest.decode(_:inputBudget:)
        let request = try originalDecode(#"{"operation":"capabilities"}"#)
        let injected = try injectedDecode(#"{"operation":"capabilities"}"#, budget())
        #expect(request.operation == injected.operation)
        let originalValidate: () throws -> Void = request.validate
        let injectedValidate: (HanlinAppleScreenCaptureInputBudget) throws -> Void = request.validate(inputBudget:)
        try originalValidate(); try injectedValidate(budget())
        let service = HanlinAppleScreenCaptureService.shared
        let original: @MainActor (HanlinScreenCaptureRequest, String, URL?, MicrophoneGrant?) async throws -> HanlinScreenCaptureResult =
            service.execute(_:ownerID:outputURL:prepareBackgroundMicrophone:)
        let withBudget: @MainActor (HanlinScreenCaptureRequest, String, URL?, MicrophoneGrant?, HanlinAppleScreenCaptureInputBudget) async throws -> HanlinScreenCaptureResult =
            service.execute(_:ownerID:outputURL:prepareBackgroundMicrophone:inputBudget:)
        let cancel: @MainActor (String) async throws -> HanlinScreenCaptureResult = service.cancel(ownerID:)
        _ = (original, withBudget, cancel)
    }

    @Test(arguments: HanlinScreenCaptureOperation.allCases) @MainActor
    func everyOperationRejectsInvalidPolicyBeforeNativeCapture(_ operation: HanlinScreenCaptureOperation) async {
        await expectScreenErrorAsync("invalid_input_budget") {
            _ = try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: operation),
                ownerID: "screen-input-admission-tests", inputBudget: budget(wire: 0))
        }
    }

    @Test(arguments: [HanlinScreenCaptureOperation.capabilities, .requestSelection, .recognizeText]) @MainActor
    func originalCancellationPrecedesAdmissionForNonCleanupOperations(_ operation: HanlinScreenCaptureOperation) async {
        let invalid = budget(wire: 0)
        let task = Task { @MainActor in
            try await HanlinAppleScreenCaptureService.shared.execute(.init(operation: operation),
                ownerID: "screen-input-admission-tests", inputBudget: invalid)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test(arguments: [HanlinScreenCaptureOperation.stop, .cancel]) @MainActor
    func cancelledCleanupStillReachesOriginalSessionValidation(_ operation: HanlinScreenCaptureOperation) async {
        let request = HanlinScreenCaptureRequest(operation: operation, sessionID: sessionID)
        let policy = budget()
        let task = Task { @MainActor in
            try await HanlinAppleScreenCaptureService.shared.execute(request,
                ownerID: "screen-input-admission-tests", inputBudget: policy)
        }
        task.cancel()
        await expectScreenErrorAsync("stale_or_missing_session") { _ = try await task.value }
    }
    #endif
}
