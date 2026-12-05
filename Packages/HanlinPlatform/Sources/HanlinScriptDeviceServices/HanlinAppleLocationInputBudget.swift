import Foundation

/// Trusted input admission for the original Core Location service. This policy
/// is supplied by native Swift callers and is never decoded from request JSON.
public struct HanlinAppleLocationInputBudget: Sendable {
    public var maximumStringUTF8Bytes: Int
    public var maximumTotalStringUTF8Bytes: Int
    public var maximumRequestJSONBytes: Int

    public static let standard = Self()

    public init(
        maximumStringUTF8Bytes: Int = 1_048_576,
        maximumTotalStringUTF8Bytes: Int = 2_097_152,
        maximumRequestJSONBytes: Int = 16_777_216
    ) {
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumTotalStringUTF8Bytes = maximumTotalStringUTF8Bytes
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
    }

    public func validate() throws {
        guard maximumStringUTF8Bytes > 0, maximumTotalStringUTF8Bytes > 0,
              maximumRequestJSONBytes > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("location_invalid_input_budget")
        }
    }

    /// Admit the actual encoded UTF-8 bytes before allocating Data or parsing a
    /// known Location envelope. This is not a permission or native-session grant.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("location_request_byte_limit_exceeded")
        }
    }

    func validateInput(_ request: HanlinLocationOperationRequest) throws {
        try validate()
        var total = 0
        for value in [request.address, request.localeIdentifier, request.purposeKey] {
            guard let value else { continue }
            let count = value.utf8.count
            guard count <= maximumStringUTF8Bytes else {
                throw HanlinAppleDeviceServiceError.invalidRequest("location_string_byte_limit_exceeded")
            }
            // total never exceeds the validated positive limit. Subtract before
            // adding so an Int.max trusted policy cannot overflow this ledger.
            guard count <= maximumTotalStringUTF8Bytes - total else {
                throw HanlinAppleDeviceServiceError.invalidRequest("location_total_string_byte_limit_exceeded")
            }
            total += count
        }
    }
}
