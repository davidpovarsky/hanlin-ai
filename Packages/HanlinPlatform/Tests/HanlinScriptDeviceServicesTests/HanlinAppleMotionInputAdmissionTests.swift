import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Motion raw-wire input admission")
struct HanlinAppleMotionInputAdmissionTests {
    @Test(arguments: [0, -1, Int.min])
    func invalidTrustedPoliciesAreRejected(_ ceiling: Int) {
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: ceiling)
        #expect(throws: HanlinAppleMotionError.invalidRequest("invalid_input_budget")) {
            try budget.validateWireByteCount(0)
        }
        #expect(throws: HanlinAppleMotionError.invalidRequest("invalid_input_budget")) {
            try HanlinMotionRequest.decode("not-json", budget: budget)
        }
    }

    @Test(arguments: [0, 1, 64])
    func knownByteCountsUseAnInclusiveBoundary(_ count: Int) throws {
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: 64)
        try budget.validateWireByteCount(count)
        #expect(budget.maximumRequestJSONBytes == 64)
    }

    @Test(arguments: [-1, 65, Int.max])
    func negativeAndExcessByteCountsAreRejected(_ count: Int) {
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: 64)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try budget.validateWireByteCount(count)
        }
    }

    @Test
    func validOriginalRequestPassesAtExactBoundary() throws {
        let json = #"{"operation":"capabilities"}"#
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        let request = try HanlinMotionRequest.decode(json, budget: budget)
        #expect(request.operation == .capabilities)
        #expect(request.sensor == nil)
        #expect(request.includeSamples == nil)
    }

    @Test
    func oneExtraWhitespaceByteIsRejected() {
        let json = #"{"operation":"capabilities"}"#
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try HanlinMotionRequest.decode(json + " ", budget: budget)
        }
    }

    @Test(arguments: ["é", "中", "😀"])
    func unicodeChargesUTF8BytesBeforeTheOriginalParser(_ key: String) {
        let json = "{\"operation\":\"capabilities\",\"\(key)\":0}"
        #expect(json.utf8.count > json.count)
        let characterBudget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try HanlinMotionRequest.decode(json, budget: characterBudget)
        }
        let byteBudget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest("unknown_or_null_operation_parameter")) {
            try HanlinMotionRequest.decode(json, budget: byteBudget)
        }
    }

    @Test
    func escapedUnicodeChargesWireSpelling() throws {
        let escaped = #"{"operati\u006fn":"capabilities"}"#
        let plain = #"{"operation":"capabilities"}"#
        #expect(escaped.utf8.count > plain.utf8.count)
        let shorter = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: plain.utf8.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try HanlinMotionRequest.decode(escaped, budget: shorter)
        }
        let exact = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: escaped.utf8.count)
        let request = try HanlinMotionRequest.decode(escaped, budget: exact)
        #expect(request.operation == .capabilities)
    }

    @Test(arguments: ["not-json", "{\"operation\":", "[null"])
    func oversizedMalformedJSONFailsAdmissionFirst(_ json: String) {
        let smaller = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count - 1)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try HanlinMotionRequest.decode(json, budget: smaller)
        }
        let exact = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        do {
            _ = try HanlinMotionRequest.decode(json, budget: exact)
            Issue.record("The original decoder must still reject malformed JSON.")
        } catch {
            #expect((error as? HanlinAppleMotionError) != .invalidRequest("request_json_byte_limit"))
        }
    }

    @Test
    func explicitLargerBudgetCanAdmitMoreThanStandard() throws {
        let count = HanlinAppleMotionInputBudget.standard.maximumRequestJSONBytes + 1
        let json = Self.paddedCapabilities(byteCount: count)
        let budget = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: count)
        let explicit: (String, HanlinAppleMotionInputBudget) throws -> HanlinMotionRequest =
            HanlinMotionRequest.decode
        let request = try explicit(json, budget)
        #expect(json.utf8.count == count)
        #expect(request.operation == .capabilities)
    }

    @Test
    func originalFunctionReferenceKeepsTheStandardPolicy() throws {
        let original: (String) throws -> HanlinMotionRequest = HanlinMotionRequest.decode
        let exact = Self.paddedCapabilities(
            byteCount: HanlinAppleMotionInputBudget.standard.maximumRequestJSONBytes)
        let request = try original(exact)
        #expect(request.operation == .capabilities)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try original(exact + " ")
        }
    }

    @Test(arguments: HanlinMotionOperation.allCases)
    func allOriginalOperationsDecodeThroughTheSamePolicy(_ operation: HanlinMotionOperation) throws {
        let json = Self.originalJSON(operation)
        let exact = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        let request = try HanlinMotionRequest.decode(json, budget: exact)
        #expect(request.operation == operation)
        if operation == .capture {
            #expect(request.includeSamples == false)
            #expect(request.maximumSampleCount == nil)
            #expect(request.referenceFrame == nil)
        }
    }

    @Test(arguments: ["budget", "inputBudget", "maximumRequestJSONBytes"])
    func JSONFieldsCannotChangeTheTrustedBudget(_ key: String) {
        let json = "{\"operation\":\"capabilities\",\"\(key)\":999999999}"
        let exact = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest("unknown_or_null_operation_parameter")) {
            try HanlinMotionRequest.decode(json, budget: exact)
        }
        let smaller = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count - 1)
        #expect(throws: HanlinAppleMotionError.invalidRequest("request_json_byte_limit")) {
            try HanlinMotionRequest.decode(json, budget: smaller)
        }
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func admittedRequestsKeepOriginalValidationErrors(_ index: Int) {
        let json: String
        let reason: String
        switch index {
        case 0:
            json = #"{"operation":"capabilities","sensor":"accelerometer"}"#
            reason = "unknown_or_null_operation_parameter"
        case 1:
            json = #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"includeSamples":null}"#
            reason = "unknown_or_null_operation_parameter"
        case 2:
            json = #"{"operation":"capture","sensor":"accelerometer","durationSeconds":0,"intervalSeconds":0.02}"#
            reason = "duration_must_fit_positive_native_nanoseconds"
        case 3:
            json = #"{"operation":"capture","durationSeconds":1,"intervalSeconds":0.02}"#
            reason = "sensor_duration_and_interval_required"
        default:
            json = #"{"operation":"capture","sensor":"gyroscope","durationSeconds":1,"intervalSeconds":0.02,"referenceFrame":"xTrueNorthZVertical"}"#
            reason = "reference_frame_requires_device_motion"
        }
        let exact = HanlinAppleMotionInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleMotionError.invalidRequest(reason)) {
            try HanlinMotionRequest.decode(json, budget: exact)
        }
    }

    @Test
    func originalFractionalDatesArePreserved() throws {
        let json = Self.originalJSON(.queryPedometer)
        let request = try HanlinMotionRequest.decode(
            json, budget: .init(maximumRequestJSONBytes: json.utf8.count))
        #expect(request.startDate?.timeIntervalSince1970 == 0.125)
        #expect(request.endDate?.timeIntervalSince1970 == 1.625)
        #expect(request.timeoutSeconds == 10)
    }

    @Test
    func admissionDoesNotImposeCaptureOrSampleQuotas() throws {
        let json = #"{"operation":"capture","sensor":"accelerometer","durationSeconds":172800,"intervalSeconds":0.5,"maximumSampleCount":9007199254740991,"includeSamples":false}"#
        let request = try HanlinMotionRequest.decode(
            json, budget: .init(maximumRequestJSONBytes: json.utf8.count))
        #expect(request.durationSeconds == 172_800)
        #expect(request.intervalSeconds == 0.5)
        #expect(request.maximumSampleCount == 9_007_199_254_740_991)
        #expect(request.includeSamples == false)
    }

    @Test
    func typedScalarValidationRemainsIndependentOfWireAdmission() throws {
        var request = HanlinMotionRequest(operation: .queryPedometer)
        request.startDate = Date(timeIntervalSince1970: -1_000_000_000.125)
        request.endDate = Date(timeIntervalSince1970: 2_000_000_000.625)
        request.timeoutSeconds = 172_800
        try request.validate()
        #expect(request.timeoutSeconds == 172_800)
        request.endDate = request.startDate
        #expect(throws: HanlinAppleMotionError.invalidRequest("pedometer_dates_and_timeout_required")) {
            try request.validate()
        }
    }

    private static func paddedCapabilities(byteCount: Int) -> String {
        let json = #"{"operation":"capabilities"}"#
        precondition(byteCount >= json.utf8.count)
        return json + String(repeating: " ", count: byteCount - json.utf8.count)
    }

    private static func originalJSON(_ operation: HanlinMotionOperation) -> String {
        switch operation {
        case .capabilities:
            #"{"operation":"capabilities"}"#
        case .authorizationStatus:
            #"{"operation":"authorization_status"}"#
        case .queryPedometer:
            #"{"operation":"query_pedometer","startDate":"1970-01-01T00:00:00.125Z","endDate":"1970-01-01T00:00:01.625Z","timeoutSeconds":10}"#
        case .capture:
            #"{"operation":"capture","sensor":"accelerometer","durationSeconds":2,"intervalSeconds":0.02,"includeSamples":false}"#
        }
    }
}
