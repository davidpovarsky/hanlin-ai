import Foundation

/// Trusted work admission for the original AlarmKit request. This immutable
/// Swift policy is deliberately not Codable and is never accepted from JSON.
/// It does not limit alarm durations, future dates, native counts, or paging.
public struct HanlinAppleAlarmInputBudget: Sendable {
    public let maximumRequestJSONBytes: Int
    public let maximumStringUTF8Bytes: Int
    public let maximumTotalStringUTF8Bytes: Int

    public static let standard = Self()

    public init(maximumRequestJSONBytes: Int = 64 * 1_048_576,
                maximumStringUTF8Bytes: Int = 1_048_576,
                maximumTotalStringUTF8Bytes: Int = 8 * 1_048_576) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
    }

    /// Check a known Alarm request before creating Data or invoking its decoder.
    /// The caller's generic Host/Tool envelope is a separate admission boundary.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_request_json_byte_limit")
        }
    }

    func validate() throws {
        guard maximumRequestJSONBytes > 0, maximumStringUTF8Bytes > 0,
              maximumTotalStringUTF8Bytes > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_alarm_input_budget")
        }
    }

    func validateRequestValues(_ request: HanlinAlarmOperationRequest) throws {
        var admission = try HanlinAppleAlarmInputAdmission(budget: self)
        // The original schedule permits only unique members of a seven-case
        // enum. Reject impossible counts before encoding or constructing Set.
        try request.schedule?.validateWeekdayCount()
        for value in [request.title, request.localeIdentifier, request.soundName,
                      request.presentation?.countdownTitle, request.presentation?.pausedTitle,
                      request.presentation?.pauseButtonTitle, request.presentation?.resumeButtonTitle,
                      request.presentation?.snoozeButtonTitle] {
            try admission.chargeString(value)
        }
    }
}

/// Request-local accounting charges each occurrence, including repeated text.
/// Subtraction avoids an overflowing accumulated byte count.
struct HanlinAppleAlarmInputAdmission {
    let budget: HanlinAppleAlarmInputBudget
    private(set) var remainingStringUTF8Bytes: Int

    init(budget: HanlinAppleAlarmInputBudget) throws {
        try budget.validate()
        self.budget = budget
        remainingStringUTF8Bytes = budget.maximumTotalStringUTF8Bytes
    }

    mutating func chargeString(_ value: String?) throws {
        guard let value else { return }
        try chargeStringByteCount(value.utf8.count)
    }

    mutating func chargeStringByteCount(_ count: Int) throws {
        guard count >= 0, count <= budget.maximumStringUTF8Bytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_string_utf8_byte_limit")
        }
        guard count <= remainingStringUTF8Bytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_total_string_utf8_byte_limit")
        }
        remainingStringUTF8Bytes -= count
    }
}
