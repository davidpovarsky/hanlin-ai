import Foundation
import HanlinPlatformContracts

/// Maps the existing ordered Host resource channel to the original native
/// left/right input contracts. This validates before resolving any file lease.
public struct HanlinAppleTabularHostRequest: Sendable {
    public let request: HanlinTabularRequest
    public let inputIndex: Int?
    public let rightInputIndex: Int?

    public static func decode(operationID: String, parametersJSON: String,
                              inputCount: Int) throws -> Self {
        guard (0...2).contains(inputCount),
              parametersJSON.utf8.count <= HanlinTabularLimits.maximumRequestBytes,
              operationID.hasPrefix("tabular."),
              let operation = HanlinTabularOperation(rawValue: String(operationID.dropFirst("tabular.".count))),
              case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
                Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinTabularRequest.invalid("host_operation_or_input_count")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinTabularRequest.invalid("host_operation_mismatch")
        }
        parameters["operation"] = .string(operation.rawValue)
        func requiresResource(_ value: HanlinJSONValue?) -> Bool {
            guard case let .object(source)? = value else { return false }
            return source["table"] == nil && source["csvBase64"] == nil
        }
        let externalInput = operation != .capabilities && requiresResource(parameters["input"])
        let externalRight = operation == .join && requiresResource(parameters["right"])
        let canonical = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let request = try HanlinTabularRequest.decode(canonical,
            externalInput: externalInput, externalRightInput: externalRight)
        guard inputCount == (externalInput ? 1 : 0) + (externalRight ? 1 : 0) else {
            throw HanlinTabularRequest.invalid("host_exact_resource_count")
        }
        return Self(request: request, inputIndex: externalInput ? 0 : nil,
                    rightInputIndex: externalRight ? (externalInput ? 1 : 0) : nil)
    }
}
