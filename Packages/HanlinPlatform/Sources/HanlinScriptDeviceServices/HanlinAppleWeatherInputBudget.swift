import Foundation

/// Trusted transport admission for the original Weather request. This immutable
/// Swift policy is not Codable and cannot be supplied by request JSON.
/// It does not limit native query dates, forecast horizons, results or paging.
public struct HanlinAppleWeatherInputBudget: Sendable {
    public let maximumRequestJSONBytes: Int

    public static let standard = Self()

    public init(maximumRequestJSONBytes: Int = 1_048_576) {
        self.maximumRequestJSONBytes = maximumRequestJSONBytes
    }

    /// Check a known Weather request before creating Data or decoding it.
    /// The caller's generic Host/Tool envelope is a separate admission boundary.
    public func validateWireByteCount(_ count: Int) throws {
        guard maximumRequestJSONBytes > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("invalid_weather_input_budget")
        }
        guard count >= 0, count <= maximumRequestJSONBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit")
        }
    }
}
