import Foundation
import HanlinPlatformContracts

/// Shared JSON admission for the original VisionKit Host and Tool. A request
/// carries native options only; the live presenter remains a non-Codable value.
public enum HanlinAppleVisionKitHostRequest: Sendable {
    case capabilities
    case document(HanlinAppleVisionKitDocumentRequest)
    case data(HanlinAppleVisionKitDataRequest)

    public var operation: HanlinAppleVisionKitOperation {
        switch self {
        case .capabilities: .capabilities
        case .document: .scanDocument
        case .data: .scanData
        }
    }

    public var operationID: String { "visionkit." + operation.rawValue }

    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int = 0) throws -> Self {
        // Admission precedes Data and JSON allocation, including the passive
        // operation. No attachment, path, presenter or caller authority is read.
        try HanlinAppleVisionKitBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        guard inputCount == 0, operationID.hasPrefix("visionkit."),
              let operation = HanlinAppleVisionKitOperation(
                rawValue: String(operationID.dropFirst("visionkit.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_host_operation_or_resources")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinAppleVisionKitError.invalidRequest("visionkit_host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        switch operation {
        case .capabilities:
            guard Set(parameters.keys) == ["operation"] else {
                throw HanlinAppleVisionKitError.invalidRequest("visionkit_capabilities_has_no_options")
            }
            return .capabilities
        case .scanDocument: return .document(try .decode(nativeJSON))
        case .scanData: return .data(try .decode(nativeJSON))
        }
    }
}
