import Foundation

public enum HanlinMediaIntelligenceOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case keyFrame = "key_frame"
    case highlights
}

public struct HanlinMediaIntelligenceRequest: Codable, Sendable {
    public var operation: HanlinMediaIntelligenceOperation
    /// Correlates the result to the resource admitted by the original host.
    /// It is not interpreted as a path, URL or Apple Photos identifier.
    public var sourceIdentifier: String?
    public var videoBase64: String?
    public init(operation: HanlinMediaIntelligenceOperation) { self.operation = operation }
    public var requestKeys: Set<String> {
        operation == .capabilities ? ["operation"] : ["operation", "sourceIdentifier", "videoBase64"]
    }
    public static func decode(_ json: String, externalVideoProvided: Bool = false) throws -> Self {
        try decode(json, externalVideoProvided: externalVideoProvided, inputBudget: .standard)
    }
    public static func decode(_ json: String, externalVideoProvided: Bool = false,
                              inputBudget: HanlinAppleMediaInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count, externalInputs: externalVideoProvided)
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String,
              let operation = HanlinMediaIntelligenceOperation(rawValue: name) else { throw invalid("operation_required") }
        try validateObject(object, keys: Self(operation: operation).requestKeys)
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalVideoProvided: externalVideoProvided, inputBudget: inputBudget)
        return request
    }
    public func validate(externalVideoProvided: Bool = false) throws {
        try validate(externalVideoProvided: externalVideoProvided, inputBudget: .standard)
    }
    public func validate(externalVideoProvided: Bool = false,
                         inputBudget: HanlinAppleMediaInputBudget) throws {
        try inputBudget.validate()
        let inlineEncodedCount = try validateSourceValues(inputBudget: inputBudget)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let data = try encoder.encode(self)
        try inputBudget.validateSerializedRequestByteCount(data.count,
            inlineEncodedByteCount: inlineEncodedCount)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Self.invalid("object_required")
        }
        try Self.validateObject(object, keys: requestKeys)
        if operation == .capabilities {
            guard !externalVideoProvided else { throw Self.invalid("capabilities_does_not_read_media") }
        } else {
            guard let sourceIdentifier, !sourceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Self.invalid("source_identifier_required")
            }
            guard (videoBase64 != nil) != externalVideoProvided else { throw Self.invalid("exactly_one_authorized_video_source_required") }
            if let videoBase64 { _ = try Self.bytes(videoBase64, inputBudget: inputBudget) }
        }
    }
    static func bytes(_ string: String) throws -> Data {
        try bytes(string, inputBudget: .standard)
    }
    static func bytes(_ string: String, inputBudget: HanlinAppleMediaInputBudget) throws -> Data {
        try validateEncodedVideoByteCount(string.utf8.count, inputBudget: inputBudget)
        guard let data = Data(base64Encoded: string), !data.isEmpty else { throw invalid("nonempty_video_base64_required") }
        let admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        try admission.validateByteCount(data.count, kind: .inline)
        guard data.count <= inputBudget.maximumTotalSnapshotByteCount / 2 else {
            throw HanlinMediaRequest.invalid("total_snapshot_byte_limit_exceeded")
        }
        return data
    }
    /// The original native consumer needs the coordinated snapshot and a private
    /// MIME-suffixed copy at the same time. These are two byte materializations
    /// of one authorized input, not two caller inputs or independent grants.
    static func maximumSnapshotByteCount(for kind: HanlinAppleMediaInputAdmission.SourceKind,
                                        inputBudget: HanlinAppleMediaInputBudget) throws -> Int {
        let admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        return min(try admission.maximumNextReadByteCount(for: kind),
                   inputBudget.maximumTotalSnapshotByteCount / 2)
    }
    private static func validateEncodedVideoByteCount(_ count: Int,
        inputBudget: HanlinAppleMediaInputBudget) throws {
        let maximum = try maximumSnapshotByteCount(for: .inline, inputBudget: inputBudget)
        guard count <= (try HanlinAppleMediaInputBudget.encodedByteCount(for: maximum)) else {
            throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
        }
    }
    private func validateSourceValues(inputBudget: HanlinAppleMediaInputBudget) throws -> Int {
        let operationBytes = operation.rawValue.utf8.count
        guard operationBytes <= inputBudget.maximumRequestOverheadByteCount,
              (sourceIdentifier?.utf8.count ?? 0) <= inputBudget.maximumRequestOverheadByteCount - operationBytes else {
            throw HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")
        }
        let inlineEncodedCount = videoBase64?.utf8.count ?? 0
        if videoBase64 != nil {
            try Self.validateEncodedVideoByteCount(inlineEncodedCount, inputBudget: inputBudget)
        }
        return inlineEncodedCount
    }
    static func invalid(_ message: String) -> HanlinAppleDeviceServiceError { .invalidRequest("media_intelligence_" + message) }
    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys), !object.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unknown_irrelevant_or_null_parameter")
        }
    }
}

public struct HanlinMediaIntelligenceCapabilities: Codable, Sendable {
    public var apiAvailable: Bool
    public var declaredVideoAnalyses: [String]
    public var minimumOSVersion: String
    public var modelReadiness: String
    public var unavailableReason: String?
}

public struct HanlinMediaIntelligenceLevel: Codable, Sendable, Equatable {
    public var timeRange: HanlinMediaTimeRange
    /// Apple's Float representation, including any non-finite state. The API
    /// does not label this value as a probability or a confidence percentage.
    public var nativeLevel: String
    public var finiteLevel: Double?
}

public struct HanlinMediaIntelligenceResult: Codable, Sendable {
    public var operation: HanlinMediaIntelligenceOperation
    public var capabilities: HanlinMediaIntelligenceCapabilities?
    public var sourceIdentifier: String?
    public var sourceDuration: HanlinMediaTime?
    public var keyFrame: HanlinMediaTime?
    public var highlights: [HanlinMediaTimeRange]?
    public var levels: [HanlinMediaIntelligenceLevel]?
    public init(operation: HanlinMediaIntelligenceOperation) { self.operation = operation }
}

public enum HanlinAppleMediaIntelligenceError: Error, LocalizedError, Sendable {
    case frameworkUnavailable
    case protectedContent
    case externalMediaReferenceUnsupported
    case noVideoTrack
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "The public MediaIntelligence API requires iOS or macOS 27 or later."
        case .protectedContent: "Protected media cannot be supplied to MediaIntelligence."
        case .externalMediaReferenceUnsupported: "MediaIntelligence requires self-contained tracks; external media references were not authorized."
        case .noVideoTrack: "The authorized asset contains no native video track."
        }
    }
}
