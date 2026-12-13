import Foundation
import HanlinPlatformContracts

/// Binds an already-admitted original Host operation to the native Speech
/// contract. This helper receives parameters, not the outer Tool/apple.invoke
/// envelope. It issues no resource authority or native model operation.
public enum HanlinAppleSpeechHostRequest {
    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int) throws -> HanlinSpeechOperationRequest {
        guard operationID.hasPrefix("speech."),
              let operation = HanlinSpeechOperation(rawValue:
                String(operationID.dropFirst("speech.".count))) else {
            throw HanlinSpeechOperationRequest.invalid("host_operation_required")
        }

        // Count is supplied by the original Host's authorized input channel.
        // No JSON field can grant a file, and a new PCM operation never resolves
        // an external audio resource. Reject counts before allocating JSON Data.
        guard operation.requiresAudio ? (0...1).contains(inputCount) : inputCount == 0 else {
            throw HanlinSpeechOperationRequest.invalid("host_resource_count_mismatch")
        }

        let usesPCMDecoder = operation.isPCMOperation
        if usesPCMDecoder {
            guard parametersJSON.utf8.count <= HanlinAppleSpeechStreamLimits.standard.maximumWireBytes else {
                throw HanlinSpeechOperationRequest.invalid("pcm_wire_byte_limit_exceeded")
            }
        }

        // Reuse the original canonical codec. File/legacy calls retain their
        // previous wire limits; the new PCM cap is not a generic envelope cap.
        guard case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinSpeechOperationRequest.invalid("host_parameters_object_required")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinSpeechOperationRequest.invalid("host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)

        if usesPCMDecoder {
            // Canonicalization and the injected operation contribute to this
            // second, native request bound. The raw parameter bound above ran
            // before the first Data/JSON allocation in this helper.
            return try HanlinSpeechOperationRequest.decodePCM(nativeJSON)
        }
        return try HanlinSpeechOperationRequest.decode(nativeJSON,
            externalAudioProvided: inputCount == 1)
    }
}
