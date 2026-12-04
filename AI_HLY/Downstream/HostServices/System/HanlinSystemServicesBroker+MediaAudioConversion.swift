import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// A known-operation admission seam over the original native request. This is
/// not the parser for an outer Tool or apple.invoke envelope.
enum HanlinAppleMediaAudioConversionHostRequest {
    nonisolated static func operation(for operationID: String) -> HanlinMediaAudioConversionOperation? {
        switch operationID {
        case "media.audio_conversion_capabilities": .capabilities
        case "media.convert_audio": .convertAudio
        default: nil
        }
    }

    nonisolated static func decode(operationID: String, parametersJSON: String,
        inputCount: Int) throws -> HanlinMediaAudioConversionRequest {
        guard let operation = operation(for: operationID) else {
            throw HanlinHostServiceError.invalidRequest("Unknown native audio conversion operation.")
        }
        guard (0...1).contains(inputCount) else {
            throw HanlinHostServiceError.invalidRequest("Audio conversion accepts exactly one inline or authorized external input.")
        }
        // Bound this original family wire before Data or JSON allocation. The
        // exact native decoder rechecks the canonical form after insertion.
        try HanlinAppleMediaInputBudget.standard.validateWireByteCount(
            parametersJSON.utf8.count, externalInputs: inputCount == 1)
        let value = try HanlinJSONValue.decodeCanonicalJSON(Data(parametersJSON.utf8), limits: .unbounded)
        guard case var .object(parameters) = value else {
            throw HanlinHostServiceError.invalidRequest("Audio conversion parameters must be an object.")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinHostServiceError.invalidRequest("Audio conversion operationID and operation parameter disagree.")
        }
        parameters["operation"] = .string(operation.rawValue)
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinMediaAudioConversionRequest.decode(json,
            externalInputCount: inputCount == 0 ? nil : inputCount)
    }
}

/// Preserve the exact native result at the root and add only original Host
/// publication metadata. Receipt serialization does not issue file authority.
struct HanlinAppleMediaAudioConversionHostResult: Encodable, Sendable {
    let nativeResult: HanlinMediaAudioConversionResult
    let hostOutputs: [HanlinAppleMediaHostOutput]?

    private enum CodingKeys: String, CodingKey { case hostOutputs }

    func encode(to encoder: any Encoder) throws {
        try nativeResult.encode(to: encoder)
        if let hostOutputs {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(hostOutputs, forKey: .hostOutputs)
        }
    }
}

extension HanlinSystemServicesBroker {
    /// One call to the original AVAudioConverter implementation. All storage,
    /// naming, artifact registration and late commit receipts remain original.
    func executeMediaAudioConversionRequest(_ request: HanlinMediaAudioConversionRequest,
        inputs: [HanlinAppleResourceInput], context: HanlinHostCallContext,
        progress: ProgressHandler?) async throws -> String {
        try requireCapability("media", in: context)
        try Task.checkCancellation()
        try request.validate(externalInputCount: inputs.isEmpty ? nil : inputs.count)

        let writesFile = request.operation == .convertAudio && request.effectiveOutputMode == .file
        let destination = writesFile ? try await Self.mediaDestination(
            stem: "audio-output", suffix: request.container.rawValue, context: context) : nil
        defer { destination?.removeIfEmpty() }
        try Task.checkCancellation()

        let result = try await HanlinAppleMediaService().executeAudioConversion(request,
            inputs: inputs, outputURL: destination?.url) { event in
                if let progress, let json = try? Self.mediaJSON(event) { await progress(json) }
            }

        let outputs: [HanlinAppleMediaHostOutput]?
        if let receipt = result.receipt, receipt.committed, receipt.outputMode == .file {
            // No cancellation/authority error may erase an already committed
            // native file. The original publisher records subsequent failures.
            if let destination {
                outputs = [await Self.mediaOutput(destination: destination, requestIndex: nil,
                    receipt: receipt, byteCount: receipt.byteCount, sha256: receipt.sha256,
                    fileExtension: receipt.fileExtension, contentType: receipt.contentType,
                    context: context)]
            } else {
                outputs = [.init(requestIndex: nil, nativeReceipt: try Self.mediaValue(receipt),
                    file: nil, artifactReceipt: nil,
                    registrationError: "The committed native audio has no matching original Host destination.",
                    namingError: nil, automaticRetryAllowed: false)]
            }
        } else {
            // A capability read or inline payload did not commit a Host file.
            try Task.checkCancellation()
            try requireCapability("media", in: context)
            outputs = nil
        }
        return try Self.mediaJSON(HanlinAppleMediaAudioConversionHostResult(
            nativeResult: result, hostOutputs: outputs))
    }
}
