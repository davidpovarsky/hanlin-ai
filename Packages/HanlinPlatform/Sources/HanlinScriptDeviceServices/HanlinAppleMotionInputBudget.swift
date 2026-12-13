import Foundation

/// Trusted transport admission for the original Motion request. This immutable
/// Swift policy is not Codable and cannot be supplied by request JSON.
/// It does not limit capture duration, sampling cadence, sample counts or dates.
public struct HanlinAppleMotionInputBudget: Sendable {
    public let maximumRequestJSONBytes: Int

    public static let standard = Self()

    public init(maximumRequestJSONBytes: Int = 1_048_576) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
    }

    /// Validate a known Motion request before creating its Data or decoding it.
    /// The caller's generic Host/Tool envelope is a separate admission boundary.
    public func validateWireByteCount(_ count: Int) throws {
        guard maximumRequestJSONBytes > 0 else {
            throw HanlinAppleMotionError.invalidRequest("invalid_input_budget")
        }
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleMotionError.invalidRequest("request_json_byte_limit")
        }
    }
}
