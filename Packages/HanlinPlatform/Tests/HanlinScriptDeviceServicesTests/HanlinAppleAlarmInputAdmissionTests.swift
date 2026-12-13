import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import AlarmKit
#endif

@Suite("Original Alarm request input admission")
struct HanlinAppleAlarmInputAdmissionTests {
    private static let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private static let now = Date(timeIntervalSince1970: 1_700_000_000)

    private static func timer(title: String = "A") -> HanlinAlarmOperationRequest {
        .init(operation: .startTimer, id: id, title: title, durationSeconds: 60, snoozeSeconds: 10)
    }

    private static func budget(wire: Int = 4_096, string: Int = 64,
                               total: Int = 512) -> HanlinAppleAlarmInputBudget {
        .init(maximumRequestJSONBytes: wire, maximumStringUTF8Bytes: string,
              maximumTotalStringUTF8Bytes: total)
    }

    private static func invalidReason(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
            return reason
        } catch {
            return "unexpected_error: \(error)"
        }
    }

    @Test
    func standardPolicyIsImmutableSwiftOnlyWorkAdmission() throws {
        let policy = HanlinAppleAlarmInputBudget.standard
        #expect(policy.maximumRequestJSONBytes == 64 * 1_048_576)
        #expect(policy.maximumStringUTF8Bytes == 1_048_576)
        #expect(policy.maximumTotalStringUTF8Bytes == 8 * 1_048_576)
        let erased: Any = policy
        #expect(!(erased is any Encodable))
        #expect(!(erased is any Decodable))
        try policy.validateWireByteCount(0)
    }

    @Test(arguments: [0, 1, 2, 3, 4, 5])
    func invalidTrustedPoliciesRejectBeforeMalformedWireOrEncoding(choice: Int) {
        let value = choice.isMultiple(of: 2) ? 0 : -1
        let policy: HanlinAppleAlarmInputBudget
        switch choice / 2 {
        case 0: policy = Self.budget(wire: value)
        case 1: policy = Self.budget(string: value)
        default: policy = Self.budget(total: value)
        }
        let rawReason = Self.invalidReason {
            _ = try HanlinAlarmOperationRequest.decode("{", inputBudget: policy)
        }
        var typed = Self.timer()
        typed.durationSeconds = .nan
        let typedReason = Self.invalidReason { try typed.validate(inputBudget: policy) }
        #expect(rawReason == "invalid_alarm_input_budget")
        #expect(typedReason == "invalid_alarm_input_budget")
    }

    @Test(arguments: ["A", "é", "אב"])
    func originalWireAcceptsExactUTF8CountAndRejectsOneByteLess(title: String) throws {
        let raw = #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":""#
            + title + #"","durationSeconds":60}"#
        let exact = Self.budget(wire: raw.utf8.count)
        let request = try HanlinAlarmOperationRequest.decode(raw, now: Self.now, inputBudget: exact)
        #expect(request.title == title)
        #expect(request.durationSeconds == 60)
        let reason = Self.invalidReason {
            _ = try HanlinAlarmOperationRequest.decode(raw, now: Self.now,
                inputBudget: Self.budget(wire: raw.utf8.count - 1))
        }
        #expect(reason == "alarm_request_json_byte_limit")
    }

    @Test(arguments: ["{{", "é{", "🙂"])
    func oversizeMalformedWireIsRejectedBeforeOriginalJSONDecoder(raw: String) {
        let reason = Self.invalidReason {
            _ = try HanlinAlarmOperationRequest.decode(raw, inputBudget: Self.budget(wire: 1))
        }
        #expect(reason == "alarm_request_json_byte_limit")
    }

    @Test(arguments: Array(0..<8))
    func everyVariableTextSiteUsesUTF8BeforeEncodingOrSemanticWork(site: Int) throws {
        func withText(_ text: String) -> HanlinAlarmOperationRequest {
            var request = Self.timer()
            var presentation = HanlinAppleAlarmPresentationOptions()
            switch site {
            case 0: request.title = text
            case 1: request.localeIdentifier = text
            case 2: request.soundName = text
            case 3: presentation.countdownTitle = text
            case 4: presentation.pausedTitle = text
            case 5: presentation.pauseButtonTitle = text
            case 6: presentation.resumeButtonTitle = text
            default: presentation.snoozeButtonTitle = text
            }
            if site >= 3 { request.presentation = presentation }
            return request
        }
        let policy = Self.budget(string: 2, total: 16)
        try withText("é").validate(now: Self.now, inputBudget: policy)
        let reason = Self.invalidReason { try withText("€").validate(now: Self.now, inputBudget: policy) }
        #expect(reason == "alarm_string_utf8_byte_limit")
    }

    @Test
    func repeatedTextChargesAllEightOccurrencesAgainstAggregate() throws {
        var request = Self.timer(title: "é")
        request.localeIdentifier = "é"
        request.soundName = "é"
        request.presentation = .init(countdownTitle: "é", pausedTitle: "é",
            pauseButtonTitle: "é", resumeButtonTitle: "é", snoozeButtonTitle: "é")
        try request.validate(inputBudget: Self.budget(string: 2, total: 16))
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(string: 2, total: 15))
        }
        #expect(reason == "alarm_total_string_utf8_byte_limit")
    }

    @Test
    func absentOptionalStringsConsumeNothingAndEmptyRetainsOriginalSemanticError() throws {
        let minimal = Self.budget(string: 1, total: 1)
        try HanlinAlarmOperationRequest(operation: .authorizationStatus).validate(inputBudget: minimal)
        try Self.timer().validate(inputBudget: minimal)
        let reason = Self.invalidReason { try Self.timer(title: "").validate(inputBudget: minimal) }
        #expect(reason == "nonempty_alarm_text")
    }

    @Test(arguments: ["/", "\\", "\""])
    func actualEncodedEscapingIsCountedSeparatelyFromTextBytes(title: String) throws {
        let request = Self.timer(title: title)
        let encoded = try JSONEncoder().encode(request)
        let policy = Self.budget(wire: encoded.count, string: 1, total: 1)
        try request.validate(inputBudget: policy)
        let reason = Self.invalidReason {
            try request.validate(inputBudget: Self.budget(wire: encoded.count - 1, string: 1, total: 1))
        }
        #expect(reason == "alarm_request_json_byte_limit")
        let raw = try #require(String(data: encoded, encoding: .utf8))
        let decoded = try HanlinAlarmOperationRequest.decode(raw, inputBudget: policy)
        #expect(decoded.title == title)
    }

    @Test
    func typedTextOverflowPrecedesNonfiniteJSONEncodingFailure() {
        var request = Self.timer(title: "abc")
        request.durationSeconds = .nan
        let reason = Self.invalidReason { try request.validate(inputBudget: Self.budget(string: 2)) }
        #expect(reason == "alarm_string_utf8_byte_limit")
    }

    @Test
    func wireCounterChecksNegativeAndIntMaxWithoutAllocatingPayloads() throws {
        let full = Self.budget(wire: Int.max, string: Int.max, total: Int.max)
        try full.validateWireByteCount(Int.max)
        try full.validateWireByteCount(0)
        let negative = Self.invalidReason { try full.validateWireByteCount(-1) }
        let excessive = Self.invalidReason {
            try Self.budget(wire: Int.max - 1).validateWireByteCount(Int.max)
        }
        #expect(negative == "alarm_request_json_byte_limit")
        #expect(excessive == "alarm_request_json_byte_limit")
    }

    @Test
    func subtractionLedgerHasExactIntMaxBoundaryAndRejectsNegativeCharges() throws {
        var admission = try HanlinAppleAlarmInputAdmission(
            budget: Self.budget(wire: Int.max, string: Int.max, total: Int.max))
        try admission.chargeStringByteCount(Int.max - 1)
        try admission.chargeStringByteCount(1)
        #expect(admission.remainingStringUTF8Bytes == 0)
        let excessive = Self.invalidReason { try admission.chargeStringByteCount(1) }
        let negative = Self.invalidReason { try admission.chargeStringByteCount(-1) }
        #expect(excessive == "alarm_total_string_utf8_byte_limit")
        #expect(negative == "alarm_string_utf8_byte_limit")
        #expect(admission.remainingStringUTF8Bytes == 0)
    }

    @Test(arguments: [false, true])
    func intrinsicWeekdayOverflowKeepsKindErrorBeforeSetAndEncoder(fixed: Bool) {
        var schedule = fixed
            ? HanlinAppleAlarmSchedule(fixedDate: Self.now.addingTimeInterval(60))
            : HanlinAppleAlarmSchedule(hour: 7, minute: 30)
        schedule.weekdays = Array(repeating: .monday, count: 8)
        let expected = fixed ? "future_fixed_alarm_schedule" : "valid_civil_alarm_schedule"
        let directReason = Self.invalidReason { try schedule.validate(now: Self.now) }
        let request = HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: Self.id,
            title: "A", schedule: schedule, preAlertSeconds: .nan)
        let requestReason = Self.invalidReason {
            try request.validate(now: Self.now, inputBudget: Self.budget())
        }
        #expect(directReason == expected)
        #expect(requestReason == expected)
    }

    @Test(arguments: [0, 1, 2])
    func nilEmptyAndAllSevenWeekdaysRetainOriginalOrderAndMeaning(choice: Int) throws {
        let allDays = Array(HanlinAppleAlarmWeekday.allCases.reversed())
        var schedule = HanlinAppleAlarmSchedule(hour: 23, minute: 59,
                                                weekdays: choice == 2 ? allDays : [])
        if choice == 0 { schedule.weekdays = nil }
        try schedule.validate(now: Self.now)
        let request = HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: Self.id,
            title: "A", schedule: schedule)
        try request.validate(now: Self.now, inputBudget: Self.budget())
        let encoded = try JSONEncoder().encode(request)
        let raw = try #require(String(data: encoded, encoding: .utf8))
        let decoded = try HanlinAlarmOperationRequest.decode(raw, now: Self.now, inputBudget: Self.budget())
        #expect(decoded.schedule == schedule)
        if choice == 2 { #expect(decoded.schedule?.weekdays == allDays) }
    }

    @Test
    func duplicateWithinIntrinsicCountRetainsOriginalCivilValidation() {
        let schedule = HanlinAppleAlarmSchedule(hour: 7, minute: 0, weekdays: [.monday, .monday])
        let directReason = Self.invalidReason { try schedule.validate(now: Self.now) }
        let request = HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: Self.id,
            title: "A", schedule: schedule)
        let requestReason = Self.invalidReason {
            try request.validate(now: Self.now, inputBudget: Self.budget())
        }
        #expect(directReason == "valid_civil_alarm_schedule")
        #expect(requestReason == "valid_civil_alarm_schedule")
    }

    @Test(arguments: [-1.0, 0.0, 1.0])
    func suppliedNowIsForwardedThroughExplicitAndOriginalValidation(delta: Double) {
        let date = Self.now.addingTimeInterval(0.125)
        let request = HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: Self.id,
            title: "A", schedule: .init(fixedDate: date))
        let now = date.addingTimeInterval(delta)
        let explicit = Self.invalidReason { try request.validate(now: now, inputBudget: Self.budget()) }
        let original = Self.invalidReason { try request.validate(now: now) }
        let expected: String? = delta < 0 ? nil : "future_fixed_alarm_schedule"
        #expect(explicit == expected)
        #expect(original == expected)
    }

    @Test
    func rawFixedDateUsesOriginalZonedDecoderAndExplicitNow() throws {
        let raw = #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"A","schedule":{"kind":"fixed","fixedDate":"2099-01-01T07:00:00+02:00"}}"#
        let date = try #require(ISO8601DateFormatter().date(from: "2099-01-01T05:00:00Z"))
        let request = try HanlinAlarmOperationRequest.decode(raw, now: date.addingTimeInterval(-1),
                                                             inputBudget: Self.budget())
        #expect(request.schedule?.fixedDate == date)
        let reason = Self.invalidReason {
            _ = try HanlinAlarmOperationRequest.decode(raw, now: date, inputBudget: Self.budget())
        }
        #expect(reason == "future_fixed_alarm_schedule")
    }

    @Test(arguments: [
        #"{"operation":"authorization_status","title":"A"}"#,
        #"{"operation":"list","state":null}"#,
        #"{"operation":"authorization_status","inputBudget":{"maximumRequestJSONBytes":99999999}}"#,
        #"{"operation":"authorization_status","maximumRequestJSONBytes":99999999}"#,
        #"{"operation":"schedule_alarm","id":"00000000-0000-0000-0000-000000000001","title":"A","schedule":{"kind":"relative","hour":7,"minute":0,"zone":"UTC"}}"#,
        #"{"operation":"start_timer","id":"00000000-0000-0000-0000-000000000001","title":"A","durationSeconds":60,"presentation":{"stopButtonTitle":"A"}}"#
    ])
    func admittedWireKeepsStrictUnknownNullAndNonSerializablePolicyErrors(raw: String) {
        let reason = Self.invalidReason {
            _ = try HanlinAlarmOperationRequest.decode(raw, now: Self.now, inputBudget: Self.budget())
        }
        #expect(reason == "unknown_null_or_invalid_alarm_field")
    }

    @Test
    func originalAndExplicitFunctionReferencesKeepAllElevenOperationIDs() throws {
        let originalDecode: (String, Date) throws -> HanlinAlarmOperationRequest = HanlinAlarmOperationRequest.decode
        let explicitDecode: (String, Date, HanlinAppleAlarmInputBudget) throws -> HanlinAlarmOperationRequest =
            HanlinAlarmOperationRequest.decode
        let raw = #"{"operation":"authorization_status"}"#
        let oldRequest = try originalDecode(raw, Self.now)
        let newRequest = try explicitDecode(raw, Self.now, Self.budget())
        let originalValidate: (Date) throws -> Void = oldRequest.validate
        let explicitValidate: (Date, HanlinAppleAlarmInputBudget) throws -> Void = newRequest.validate
        try originalValidate(Self.now)
        try explicitValidate(Self.now, Self.budget())
        #expect(oldRequest.operation == newRequest.operation)
        #expect(HanlinAlarmOperation.allCases.map(\.rawValue) == [
            "authorization_status", "request_authorization", "list", "get", "schedule_alarm",
            "start_timer", "pause", "resume", "stop", "cancel", "snooze"
        ])
    }

    @Test
    func smallTextPolicyDoesNotBecomeDurationDateOrPagingQuota() throws {
        let policy = Self.budget(string: 1, total: 1)
        try HanlinAlarmOperationRequest(operation: .startTimer, id: Self.id, title: "A",
            durationSeconds: 100 * 365 * 86_400, snoozeSeconds: 0.125).validate(inputBudget: policy)
        try HanlinAlarmOperationRequest(operation: .scheduleAlarm, id: Self.id, title: "A",
            schedule: .init(fixedDate: Date(timeIntervalSince1970: 253_402_300_799)))
            .validate(now: Self.now, inputBudget: policy)
        try HanlinAlarmOperationRequest(operation: .list, limit: Int.max, offset: Int.max)
            .validate(inputBudget: policy)
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
    /// Compiled by the separate generic iOS gate, deliberately never invoked:
    /// this verifies the retained function-reference APIs without a manager,
    /// permission prompt, native configuration, or alarm side effect.
    @MainActor
    private static func retainedNativeFunctionReferences(_ service: HanlinAppleAlarmService) {
        let originalExecute: (HanlinAlarmOperationRequest) async throws -> HanlinAlarmOperationResult =
            service.execute
        let explicitExecute: (HanlinAlarmOperationRequest, HanlinAppleAlarmInputBudget) async throws
            -> HanlinAlarmOperationResult = service.execute
        let originalConfiguration: (HanlinAlarmOperationRequest) throws
            -> AlarmManager.AlarmConfiguration<HanlinAppleAlarmMetadata> = HanlinAppleAlarmService.configuration
        let explicitConfiguration: (HanlinAlarmOperationRequest, HanlinAppleAlarmInputBudget) throws
            -> AlarmManager.AlarmConfiguration<HanlinAppleAlarmMetadata> = HanlinAppleAlarmService.configuration
        _ = originalExecute
        _ = explicitExecute
        _ = originalConfiguration
        _ = explicitConfiguration
    }
    #endif
}
