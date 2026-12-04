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
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String,
              let operation = HanlinMediaIntelligenceOperation(rawValue: name) else { throw invalid("operation_required") }
        try validateObject(object, keys: Self(operation: operation).requestKeys)
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalVideoProvided: externalVideoProvided)
        return request
    }
    public func validate(externalVideoProvided: Bool = false) throws {
        guard let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] else {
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
            if let videoBase64 { _ = try Self.bytes(videoBase64) }
        }
    }
    static func bytes(_ string: String) throws -> Data {
        guard let data = Data(base64Encoded: string), !data.isEmpty else { throw invalid("nonempty_video_base64_required") }
        return data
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
