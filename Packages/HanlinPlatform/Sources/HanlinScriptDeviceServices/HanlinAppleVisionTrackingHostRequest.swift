import Foundation
import HanlinPlatformContracts

/// Admission over the original tracking request and trusted native budget.
/// JSON contains ordered frame data and options, never file or session authority.
public enum HanlinAppleVisionTrackingHostRequest {
    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int, budget: HanlinAppleVisionTrackingBudget = .standard
    ) throws -> HanlinAppleVisionTrackingRequest {
        try budget.validateWireByteCount(parametersJSON.utf8.count)
        guard operationID == "vision.track_object", inputCount >= 0,
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_host_operation_or_input_count")
        }
        if let supplied = parameters["operation"], supplied != .string("track_object") {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_host_operation_mismatch")
        }
        parameters["operation"] = .string("track_object")
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinAppleVisionTrackingRequest.decode(json,
            externalInputCount: inputCount, budget: budget)
    }

    /// Original compatibility resolvers already return caller-authorized Data.
    /// Admit each returned value before retaining it or resolving another frame.
    /// File inputs remain bounded by the original coordinated native snapshot.
    public static func admitResourceBytes(_ count: Int, totalBytes: inout Int,
                                         budget: HanlinAppleVisionTrackingBudget = .standard) throws {
        try budget.validate()
        guard totalBytes >= 0, totalBytes <= budget.maximumTotalFrameBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_accumulated_byte_count")
        }
        try budget.admitBytes(count, total: &totalBytes)
    }
}
