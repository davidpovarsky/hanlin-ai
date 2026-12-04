import Foundation
import HanlinPlatformContracts

/// The original Host has no resource to resolve for caller-supplied text.
/// This helper admits only the native family's fields, never paths or grants.
public enum HanlinAppleDataDetectionHostRequest {
    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int) throws -> HanlinDataDetectionRequest {
        guard inputCount == 0, parametersJSON.utf8.count <= HanlinDataDetectionRequest.maximumRequestBytes,
              operationID.hasPrefix("dataDetection."),
              let operation = HanlinDataDetectionOperation(rawValue:
                String(operationID.dropFirst("dataDetection.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinDataDetectionRequest.invalid("host_operation_or_resource_count")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinDataDetectionRequest.invalid("host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        return try HanlinDataDetectionRequest.decode(String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self))
    }
}
