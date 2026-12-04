import Foundation
import HanlinPlatformContracts

/// Admission for the original no-input Host channel. The native request owns
/// text, voice, audio limits and output defaults; JSON never issues a file grant.
public enum HanlinAppleSpeechSynthesisHostRequest {
    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int) throws -> HanlinSpeechSynthesisRequest {
        guard inputCount == 0, parametersJSON.utf8.count <= 262_144,
              operationID.hasPrefix("speechSynthesis."),
              let operation = HanlinSpeechSynthesisOperation(rawValue:
                String(operationID.dropFirst("speechSynthesis.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinSpeechSynthesisRequest.invalid("host_operation_or_resource_count")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinSpeechSynthesisRequest.invalid("host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinSpeechSynthesisRequest.decode(nativeJSON)
    }
}
