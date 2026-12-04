import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Weather raw-wire input admission")
struct HanlinAppleWeatherInputAdmissionTests {
    @Test(arguments: [0, -1, Int.min])
    func invalidTrustedPoliciesAreRejected(_ ceiling: Int) {
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: ceiling)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("invalid_weather_input_budget")) {
            try budget.validateWireByteCount(0)
        }
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("invalid_weather_input_budget")) {
            try HanlinWeatherOperationRequest.decode("not-json", budget: budget)
        }
    }

    @Test(arguments: [0, 1, 64])
    func knownByteCountsUseAnInclusiveBoundary(_ count: Int) throws {
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: 64)
        try budget.validateWireByteCount(count)
        #expect(budget.maximumRequestJSONBytes == 64)
    }

    @Test(arguments: [-1, 65, Int.max])
    func negativeAndExcessByteCountsAreRejected(_ count: Int) {
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: 64)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try budget.validateWireByteCount(count)
        }
    }

    @Test
    func validOriginalRequestPassesAtExactBoundary() throws {
        let json = #"{"operation":"attribution"}"#
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        let request = try HanlinWeatherOperationRequest.decode(json, budget: budget)
        #expect(request.operation == .attribution)
        #expect(request.coordinate == nil && request.units == nil)
        #expect(request.startDate == nil && request.endDate == nil)
        #expect(request.limit == nil && request.offset == nil)
    }

    @Test
    func oneExtraWhitespaceByteIsRejected() {
        let json = #"{"operation":"attribution"}"#
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try HanlinWeatherOperationRequest.decode(json + " ", budget: budget)
        }
    }

    @Test(arguments: ["é", "中", "😀"])
    func unicodeChargesUTF8BytesBeforeTheOriginalParser(_ key: String) {
        let json = "{\"operation\":\"attribution\",\"\(key)\":0}"
        #expect(json.utf8.count > json.count)
        let characterBudget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try HanlinWeatherOperationRequest.decode(json, budget: characterBudget)
        }
        let byteBudget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("unknown_or_nonobject_apple_request")) {
            try HanlinWeatherOperationRequest.decode(json, budget: byteBudget)
        }
    }

    @Test
    func escapedUnicodeChargesWireSpelling() throws {
        let escaped = #"{"operati\u006fn":"attribution"}"#
        let plain = #"{"operation":"attribution"}"#
        #expect(escaped.utf8.count > plain.utf8.count)
        let shorter = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: plain.utf8.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try HanlinWeatherOperationRequest.decode(escaped, budget: shorter)
        }
        let exact = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: escaped.utf8.count)
        let request = try HanlinWeatherOperationRequest.decode(escaped, budget: exact)
        #expect(request.operation == .attribution)
    }

    @Test(arguments: ["not-json", "{\"operation\":", "[null"])
    func oversizedMalformedJSONFailsAdmissionFirst(_ json: String) {
        let smaller = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count - 1)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try HanlinWeatherOperationRequest.decode(json, budget: smaller)
        }
        let exact = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        do {
            _ = try HanlinWeatherOperationRequest.decode(json, budget: exact)
            Issue.record("The original decoder must still reject malformed JSON.")
        } catch {
            #expect((error as? HanlinAppleDeviceServiceError) != .invalidRequest("weather_request_json_byte_limit"))
        }
    }

    @Test
    func explicitLargerBudgetCanAdmitMoreThanStandard() throws {
        let count = HanlinAppleWeatherInputBudget.standard.maximumRequestJSONBytes + 1
        let json = Self.paddedAttribution(byteCount: count)
        let budget = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: count)
        let explicit: (String, HanlinAppleWeatherInputBudget) throws -> HanlinWeatherOperationRequest =
            HanlinWeatherOperationRequest.decode
        let request = try explicit(json, budget)
        #expect(json.utf8.count == count)
        #expect(request.operation == .attribution)
    }

    @Test
    func originalFunctionReferenceKeepsTheStandardPolicy() throws {
        let original: (String) throws -> HanlinWeatherOperationRequest = HanlinWeatherOperationRequest.decode
        let exact = Self.paddedAttribution(
            byteCount: HanlinAppleWeatherInputBudget.standard.maximumRequestJSONBytes)
        let request = try original(exact)
        #expect(request.operation == .attribution)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try original(exact + " ")
        }
    }

    @Test(arguments: HanlinWeatherOperation.allCases)
    func allOriginalOperationsDecodeThroughTheSamePolicy(_ operation: HanlinWeatherOperation) throws {
        let json = Self.originalJSON(operation)
        let exact = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        let request = try HanlinWeatherOperationRequest.decode(json, budget: exact)
        #expect(request.operation == operation)
        #expect(request.units == nil)
        #expect(request.startDate == nil && request.endDate == nil)
        #expect(request.limit == nil && request.offset == nil)
        if operation == .attribution {
            #expect(request.coordinate == nil)
        } else {
            #expect(request.coordinate == .init(latitude: 0, longitude: 0))
        }
    }

    @Test(arguments: ["budget", "inputBudget", "maximumRequestJSONBytes"])
    func JSONFieldsCannotChangeTheTrustedBudget(_ key: String) {
        let json = "{\"operation\":\"attribution\",\"\(key)\":999999999}"
        let exact = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("unknown_or_nonobject_apple_request")) {
            try HanlinWeatherOperationRequest.decode(json, budget: exact)
        }
        let smaller = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count - 1)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")) {
            try HanlinWeatherOperationRequest.decode(json, budget: smaller)
        }
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func admittedRequestsKeepOriginalNullAndValidationSemantics(_ index: Int) throws {
        if index == 0 {
            let json = #"{"operation":"hourly","coordinate":{"latitude":0,"longitude":0},"units":null,"startDate":null,"endDate":null,"limit":null,"offset":null}"#
            let request = try HanlinWeatherOperationRequest.decode(
                json, budget: .init(maximumRequestJSONBytes: json.utf8.count))
            #expect(request.units == nil && request.startDate == nil && request.endDate == nil)
            #expect(request.limit == nil && request.offset == nil)
            return
        }
        let json: String
        let reason: String
        switch index {
        case 1:
            json = #"{"operation":"current","coordinate":null}"#
            reason = "weather_coordinate_required"
        case 2:
            json = #"{"operation":"attribution","coordinate":{"latitude":0,"longitude":0}}"#
            reason = "unknown_or_nonobject_apple_request"
        case 3:
            json = #"{"operation":"hourly","coordinate":{"latitude":0,"longitude":0},"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-01T00:00:00Z"}"#
            reason = "ordered_weather_interval"
        default:
            json = #"{"operation":"daily","coordinate":{"latitude":0,"longitude":0},"limit":0}"#
            reason = "positive_weather_limit"
        }
        let exact = HanlinAppleWeatherInputBudget(maximumRequestJSONBytes: json.utf8.count)
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest(reason)) {
            try HanlinWeatherOperationRequest.decode(json, budget: exact)
        }
    }

    @Test
    func originalFractionalDatesArePreserved() throws {
        let json = #"{"operation":"hourlyStatistics","coordinate":{"latitude":0,"longitude":0},"startDate":"1970-01-01T02:00:00.125+02:00","endDate":"1970-01-01T00:00:01.625Z","units":"imperial","offset":0}"#
        let request = try HanlinWeatherOperationRequest.decode(
            json, budget: .init(maximumRequestJSONBytes: json.utf8.count))
        #expect(request.startDate?.timeIntervalSince1970 == 0.125)
        #expect(request.endDate?.timeIntervalSince1970 == 1.625)
        #expect(request.units == .imperial && request.offset == 0)
    }

    @Test
    func admissionDoesNotImposeDateOrPagingQuotas() throws {
        let json = #"{"operation":"monthlyStatistics","coordinate":{"latitude":0,"longitude":0},"startDate":"1970-01-01T00:00:00Z","endDate":"2070-01-01T00:00:00Z","limit":9223372036854775807,"offset":9223372036854775807}"#
        let request = try HanlinWeatherOperationRequest.decode(
            json, budget: .init(maximumRequestJSONBytes: json.utf8.count))
        let start = try #require(request.startDate)
        let end = try #require(request.endDate)
        #expect(end.timeIntervalSince(start) > 3_000_000_000)
        #expect(request.limit == Int.max && request.offset == Int.max)
    }

    @Test
    func typedScalarValidationRemainsIndependentOfWireAdmission() throws {
        var request = HanlinWeatherOperationRequest(
            operation: .dailyStatistics, coordinate: .init(latitude: 0, longitude: 0),
            units: .metric, startDate: Date(timeIntervalSince1970: -1_000_000_000.125),
            endDate: Date(timeIntervalSince1970: 2_000_000_000.625), limit: Int.max, offset: 0)
        try request.validate()
        #expect(request.limit == Int.max && request.offset == 0)
        request.endDate = request.startDate
        #expect(throws: HanlinAppleDeviceServiceError.invalidRequest("ordered_weather_interval")) {
            try request.validate()
        }
    }

    private static func paddedAttribution(byteCount: Int) -> String {
        let json = #"{"operation":"attribution"}"#
        precondition(byteCount >= json.utf8.count)
        return json + String(repeating: " ", count: byteCount - json.utf8.count)
    }

    private static func originalJSON(_ operation: HanlinWeatherOperation) -> String {
        if operation == .attribution { return #"{"operation":"attribution"}"# }
        return "{\"operation\":\"\(operation.rawValue)\",\"coordinate\":{\"latitude\":0,\"longitude\":0}}"
    }
}
