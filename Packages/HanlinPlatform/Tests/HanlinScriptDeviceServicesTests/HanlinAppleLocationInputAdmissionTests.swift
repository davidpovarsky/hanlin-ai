import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Location input admission")
struct HanlinAppleLocationInputAdmissionTests {
    private func policy(string: Int = 16, total: Int = 32, wire: Int = 4_096) -> HanlinAppleLocationInputBudget {
        .init(maximumStringUTF8Bytes: string, maximumTotalStringUTF8Bytes: total,
              maximumRequestJSONBytes: wire)
    }

    private func invalid(_ expected: String, _ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected original Location rejection: \(expected)")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            #expect(reason == expected)
        } catch {
            Issue.record("Unexpected rejection: \(error)")
        }
    }

    private func request(field: String, value: String) -> HanlinLocationOperationRequest {
        switch field {
        case "address": .init(operation: .geocodeAddress, address: value)
        case "localeIdentifier": .init(operation: .reverseGeocode, localeIdentifier: value,
                                       coordinate: .init(latitude: 0, longitude: 0))
        default: .init(operation: .requestFullAccuracy, purposeKey: value)
        }
    }

    @Test(arguments: Array(0..<6))
    func invalidTrustedBudgetsPrecedeInput(index: Int) {
        var budget = policy()
        switch index {
        case 0: budget.maximumStringUTF8Bytes = 0
        case 1: budget.maximumStringUTF8Bytes = -1
        case 2: budget.maximumTotalStringUTF8Bytes = 0
        case 3: budget.maximumTotalStringUTF8Bytes = -1
        case 4: budget.maximumRequestJSONBytes = 0
        default: budget.maximumRequestJSONBytes = -1
        }
        invalid("location_invalid_input_budget") {
            try budget.validateWireByteCount(0)
        }
        invalid("location_invalid_input_budget") {
            try HanlinLocationOperationRequest(operation: .authorizationStatus).validate(inputBudget: budget)
        }
    }

    @Test(arguments: [-1, 0, 8, 9])
    func actualWireCountUsesAnInclusiveBoundary(count: Int) throws {
        let budget = policy(wire: 8)
        if (0...8).contains(count) {
            try budget.validateWireByteCount(count)
        } else {
            invalid("location_request_byte_limit_exceeded") {
                try budget.validateWireByteCount(count)
            }
        }
    }

    @Test(arguments: ["xxxxxxxxx", "😀😀x"])
    func oversizedMalformedJSONIsRejectedBeforeParsing(json: String) {
        #expect(json.utf8.count == 9)
        invalid("location_request_byte_limit_exceeded") {
            _ = try HanlinLocationOperationRequest.decode(json, inputBudget: policy(wire: 8))
        }
    }

    @Test(arguments: ["AAAA", "éé", "אב", "😀"])
    func semanticAdmissionCountsUTF8AndPreservesExactText(value: String) throws {
        #expect(value.utf8.count == 4)
        let original = request(field: "address", value: value)
        try original.validate(inputBudget: policy(string: 4, total: 4))
        #expect(original.address == value)
        invalid("location_string_byte_limit_exceeded") {
            try original.validate(inputBudget: policy(string: 3, total: 4))
        }
    }

    @Test(arguments: ["address", "localeIdentifier", "purposeKey"])
    func everySemanticFieldIsBoundedBeforeItsOriginalValidation(field: String) {
        // Whitespace would otherwise reach trimming/semantic validation.
        let original = request(field: field, value: String(repeating: " ", count: 9))
        invalid("location_string_byte_limit_exceeded") {
            try original.validate(inputBudget: policy(string: 8))
        }
    }

    @Test
    func repeatedStringsConsumeAggregateBudgetWithoutDeduplication() throws {
        let original = HanlinLocationOperationRequest(operation: .geocodeAddress,
                                                       address: "abcd", localeIdentifier: "abcd")
        try original.validate(inputBudget: policy(string: 4, total: 8))
        invalid("location_total_string_byte_limit_exceeded") {
            try original.validate(inputBudget: policy(string: 4, total: 7))
        }
    }

    @Test(arguments: ["address", "localeIdentifier", "purposeKey"])
    func typedInputsDoNotAcquireAnEncodedWireRequirement(field: String) throws {
        let text = String(repeating: "x", count: 64)
        let original = request(field: field, value: text)
        let budget = policy(string: 64, total: 64, wire: 1)
        try original.validate(inputBudget: budget)
        #expect(original.address == (field == "address" ? text : nil))
        let data = try JSONEncoder().encode(original)
        let json = try #require(String(data: data, encoding: .utf8))
        invalid("location_request_byte_limit_exceeded") {
            _ = try HanlinLocationOperationRequest.decode(json, inputBudget: budget)
        }
    }

    @Test(arguments: HanlinLocationOperation.allCases)
    func originalOperationsRemainValidThroughTheBudgetOverload(operation: HanlinLocationOperation) throws {
        let original: HanlinLocationOperationRequest
        switch operation {
        case .authorizationStatus, .requestAccess:
            original = .init(operation: operation)
        case .requestFullAccuracy:
            original = .init(operation: operation, purposeKey: "purpose")
        case .currentLocation:
            original = .init(operation: operation, forceRequest: false, maximumAgeSeconds: 0,
                             maximumHorizontalAccuracyMeters: 0, configuration: .maritime)
        case .geocodeAddress:
            original = .init(operation: operation, address: "address", localeIdentifier: "he")
        case .reverseGeocode:
            original = .init(operation: operation, coordinate: .init(latitude: 32, longitude: 35))
        case .distance:
            original = .init(operation: operation, coordinate: .init(latitude: 32, longitude: 35),
                             destination: .init(latitude: -32, longitude: -35))
        }
        try original.validate(inputBudget: policy())
        let data = try JSONEncoder().encode(original)
        let json = try #require(String(data: data, encoding: .utf8))
        let decoded = try HanlinLocationOperationRequest.decode(json, inputBudget: policy())
        #expect(decoded.operation == original.operation)
        #expect(decoded.forceRequest == original.forceRequest)
        #expect(decoded.maximumAgeSeconds == original.maximumAgeSeconds)
        #expect(decoded.configuration == original.configuration)
    }

    @Test(arguments: ["address", "localeIdentifier", "coordinate", "destination", "forceRequest",
                      "maximumAgeSeconds", "maximumHorizontalAccuracyMeters", "configuration", "purposeKey"])
    func populatedIrrelevantTypedFieldsDoNotBecomeAbsent(field: String) {
        var original = HanlinLocationOperationRequest(operation: .authorizationStatus)
        switch field {
        case "address": original.address = "a"
        case "localeIdentifier": original.localeIdentifier = "he"
        case "coordinate": original.coordinate = .init(latitude: 0, longitude: 0)
        case "destination": original.destination = .init(latitude: 0, longitude: 0)
        case "forceRequest": original.forceRequest = false
        case "maximumAgeSeconds": original.maximumAgeSeconds = 0
        case "maximumHorizontalAccuracyMeters": original.maximumHorizontalAccuracyMeters = 0
        case "configuration": original.configuration = .default
        default: original.purposeKey = "purpose"
        }
        invalid("unknown_or_nonobject_apple_request") {
            try original.validate(inputBudget: policy())
        }
    }

    @Test(arguments: [
        #"{"operation":"authorization_status","address":null}"#,
        #"{"operation":"reverse_geocode","coordinate":{"latitude":0,"longitude":0,"extra":1}}"#,
        #"{"operation":"current_location","destination":null}"#
    ])
    func rawObjectValidationStillChecksNullAndNestedUnknownKeys(json: String) {
        #expect(throws: (any Error).self) {
            try HanlinLocationOperationRequest.decode(json, inputBudget: policy())
        }
    }

    @Test(arguments: ["inputBudget", "maximumStringUTF8Bytes", "maximumTotalStringUTF8Bytes", "maximumRequestJSONBytes"])
    func JSONCannotSupplyTheTrustedPolicy(field: String) throws {
        let data = try JSONSerialization.data(withJSONObject: ["operation": "authorization_status", field: 999])
        let json = try #require(String(data: data, encoding: .utf8))
        invalid("unknown_or_nonobject_apple_request") {
            _ = try HanlinLocationOperationRequest.decode(json, inputBudget: policy())
        }
    }

    @Test(arguments: [0.0, Double.leastNonzeroMagnitude, Double.greatestFiniteMagnitude])
    func bytePolicyDoesNotIntroduceLocationQualityOrAgeCaps(value: Double) throws {
        let original = HanlinLocationOperationRequest(operation: .currentLocation, maximumAgeSeconds: value,
                                                       maximumHorizontalAccuracyMeters: value)
        try original.validate(inputBudget: policy(string: 1, total: 1, wire: 1))
        #expect(original.maximumAgeSeconds == value)
        #expect(original.maximumHorizontalAccuracyMeters == value)
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity])
    func directValidationStillRejectsNonfiniteConstraints(value: Double) {
        invalid("nonnegative_finite_location_constraint") {
            try HanlinLocationOperationRequest(operation: .currentLocation, maximumAgeSeconds: value)
                .validate(inputBudget: policy())
        }
        invalid("nonnegative_finite_location_constraint") {
            try HanlinLocationOperationRequest(operation: .currentLocation, maximumHorizontalAccuracyMeters: value)
                .validate(inputBudget: policy())
        }
    }

    @Test
    func maximumTrustedLimitsRemainOverflowSafe() throws {
        let budget = policy(string: Int.max, total: Int.max, wire: Int.max)
        try budget.validateWireByteCount(Int.max)
        try HanlinLocationOperationRequest(operation: .geocodeAddress, address: "abcd",
                                            localeIdentifier: "he").validate(inputBudget: budget)
    }

    @Test(arguments: ["address", "localeIdentifier", "purposeKey"])
    func admittedWhitespaceStillUsesTheOriginalSemanticValidation(field: String) {
        let value = "\u{2003}"
        #expect(value.utf8.count == 3)
        let reason = switch field {
        case "address": "geocoding_address"
        case "localeIdentifier": "location_locale"
        default: "location_accuracy_purpose_key"
        }
        invalid(reason) {
            try request(field: field, value: value).validate(inputBudget: policy(string: 3, total: 3))
        }
    }

    @Test
    func rawJSONEscapingIsCountedBeforeUnescaping() throws {
        let plain = #"{"operation":"geocode_address","address":"/"}"#
        let escaped = #"{"operation":"geocode_address","address":"\u002f"}"#
        #expect(escaped.utf8.count > plain.utf8.count)
        let budget = policy(wire: plain.utf8.count)
        let admitted = try HanlinLocationOperationRequest.decode(plain, inputBudget: budget)
        #expect(admitted.address == "/")
        invalid("location_request_byte_limit_exceeded") {
            _ = try HanlinLocationOperationRequest.decode(escaped, inputBudget: budget)
        }
    }

    @Test
    func existingEntryPointsApplyTheStandardSemanticBound() throws {
        let count = HanlinAppleLocationInputBudget.standard.maximumStringUTF8Bytes
        let exact = String(repeating: "x", count: count)
        try HanlinLocationOperationRequest(operation: .geocodeAddress, address: exact).validate()
        let over = exact + "x"
        invalid("location_string_byte_limit_exceeded") {
            try HanlinLocationOperationRequest(operation: .geocodeAddress, address: over).validate()
        }
        let data = try JSONEncoder().encode(HanlinLocationOperationRequest(operation: .geocodeAddress, address: over))
        let json = try #require(String(data: data, encoding: .utf8))
        invalid("location_string_byte_limit_exceeded") {
            _ = try HanlinLocationOperationRequest.decode(json)
        }
    }

    @Test
    func originalPublicRequestSymbolsAndNilDefaultsRemainCallable() throws {
        let decode: (String) throws -> HanlinLocationOperationRequest = HanlinLocationOperationRequest.decode
        let original = HanlinLocationOperationRequest(operation: .currentLocation)
        let validate: () throws -> Void = original.validate
        try validate()
        let result = try decode(#"{"operation":"current_location"}"#)
        #expect(result.operation == original.operation)
        #expect(result.forceRequest == nil)
        #expect(result.maximumAgeSeconds == nil)
        #expect(result.maximumHorizontalAccuracyMeters == nil)
        #expect(result.configuration == nil)
    }
}

#if os(iOS)
// Compile-only public call shapes, never a test and never invoked. The affected
// original iOS service closure must still typecheck every existing default call
// and the trusted overloads without constructing a CLLocationManager here.
@MainActor
private func originalLocationServicePublicCallShapes(_ service: HanlinAppleLocationService,
                                                     budget: HanlinAppleLocationInputBudget) async throws {
    let request = HanlinLocationOperationRequest(operation: .authorizationStatus)
    _ = try await service.execute(request)
    _ = try await service.execute(request, inputBudget: budget)
    _ = try await service.requestFullAccuracy(purposeKey: "purpose")
    _ = try await service.requestFullAccuracy(purposeKey: "purpose", inputBudget: budget)
    _ = try await service.currentLocation()
    _ = try await service.currentLocation(inputBudget: budget)
    _ = try await service.currentLocation(forceRequest: false, maximumAgeSeconds: nil,
                                          maximumHorizontalAccuracyMeters: nil, configuration: .default)
    _ = try await service.geocodeAddress("address")
    _ = try await service.geocodeAddress("address", inputBudget: budget)
    _ = try await service.geocodeAddress("address", localeIdentifier: "he")
    _ = try await service.reverseGeocode(latitude: 0, longitude: 0)
    _ = try await service.reverseGeocode(latitude: 0, longitude: 0, inputBudget: budget)
    _ = try await service.reverseGeocode(latitude: 0, longitude: 0, localeIdentifier: "he")
}
#endif
