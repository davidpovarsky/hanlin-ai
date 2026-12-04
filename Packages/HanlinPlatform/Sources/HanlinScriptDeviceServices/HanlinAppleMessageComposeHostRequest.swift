import Foundation
import HanlinPlatformContracts

/// Projects the original JSON Host envelope into the native MessageUI contract.
/// Metadata does not grant file access or authorize presentation or submission.
public enum HanlinAppleMessageComposeHostRequest {
    public static func decode(operationID: String, parametersJSON: String) throws -> HanlinAppleMessageComposeRequest {
        guard parametersJSON.utf8.count <= HanlinAppleMessageComposeRequest.maximumWireBytes,
              operationID.hasPrefix("message_compose."),
              let operation = HanlinAppleMessageComposeOperation(rawValue:
                String(operationID.dropFirst("message_compose.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinAppleMessageComposeError.invalidRequest("host_operation_or_parameters")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinAppleMessageComposeError.invalidRequest("host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinAppleMessageComposeRequest.decode(nativeJSON)
    }
}
