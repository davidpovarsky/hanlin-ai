import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Admission for an already selected original VideoToolbox query. The generic
/// Tool/apple.invoke envelope is outside this known-operation boundary.
enum HanlinAppleMediaVideoCodecHostRequest {
    nonisolated static func operation(for operationID: String) -> HanlinMediaVideoCodecOperation? {
        switch operationID {
        case "media.video_encoders": .encoders
        case "media.video_encoder_properties": .encoderProperties
        case "media.video_hardware_decode": .hardwareDecode
        default: nil
        }
    }

    nonisolated static func decode(operationID: String, parametersJSON: String,
        inputCount: Int) throws -> HanlinMediaVideoCodecRequest {
        guard let operation = operation(for: operationID) else {
            throw HanlinHostServiceError.invalidRequest("Unknown native video codec query.")
        }
        guard inputCount == 0 else {
            throw HanlinHostServiceError.invalidRequest("Video codec queries do not accept input files.")
        }
        let limits = HanlinMediaVideoCodecLimits.standard
        try limits.validateWireByteCount(parametersJSON.utf8.count)
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(parametersJSON.utf8), limits: .unbounded)
        guard case var .object(parameters) = value else {
            throw HanlinHostServiceError.invalidRequest("Video codec parameters must be an object.")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinHostServiceError.invalidRequest("Video codec operationID and operation parameter disagree.")
        }
        parameters["operation"] = .string(operation.rawValue)
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        // The original decoder checks the complete canonical request, including
        // the injected operation, strict field types and native query defaults.
        return try HanlinMediaVideoCodecRequest.decode(json, limits: limits)
    }
}

extension HanlinSystemServicesBroker {
    /// One original query; no codec session, media file, artifact or native
    /// commit is created. A cancelled/revoked read has no receipt to preserve.
    func executeMediaVideoCodecRequest(_ request: HanlinMediaVideoCodecRequest,
        context: HanlinHostCallContext) async throws -> String {
        try requireCapability("media", in: context)
        try Task.checkCancellation()
        try request.validate()
        let result = try await HanlinAppleMediaService().executeVideoCodec(request)
        try Task.checkCancellation()
        try requireCapability("media", in: context)
        return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
    }
}
