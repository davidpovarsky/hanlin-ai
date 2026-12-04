import Foundation

public enum HanlinMusicUnderstandingOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case analyze
}

/// The six analysis types declared by the public MusicUnderstanding SDK.
/// This list does not assert that a particular device has ready native models.
public enum HanlinMusicAnalysis: String, Codable, CaseIterable, Sendable {
    case instrumentActivity = "instrument_activity"
    case loudness, pace, rhythm, structure, key
}

public struct HanlinMusicUnderstandingRequest: Codable, Sendable {
    public var operation: HanlinMusicUnderstandingOperation
    public var audioBase64: String?
    public var analyses: [HanlinMusicAnalysis]?
    public init(operation: HanlinMusicUnderstandingOperation) { self.operation = operation }

    public var requestKeys: Set<String> {
        operation == .capabilities ? ["operation"] : ["operation", "audioBase64", "analyses"]
    }

    public static func decode(_ json: String, externalAudioProvided: Bool = false) throws -> Self {
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinMusicUnderstandingOperation(rawValue: raw) else { throw invalid("operation_required") }
        try validateObject(object, keys: Self(operation: operation).requestKeys)
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalAudioProvided: externalAudioProvided)
        return request
    }

    public func validate(externalAudioProvided: Bool = false) throws {
        let data = try JSONEncoder().encode(self)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Self.invalid("object_required") }
        try Self.validateObject(object, keys: requestKeys)
        if operation == .analyze {
            guard (audioBase64 != nil) != externalAudioProvided else { throw Self.invalid("exactly_one_authorized_audio_source_required") }
            if let audioBase64 { _ = try Self.bytes(audioBase64) }
            guard let analyses, !analyses.isEmpty,
                  Set(analyses).count == analyses.count else { throw Self.invalid("nonempty_unique_analysis_selection_required") }
        } else if externalAudioProvided { throw Self.invalid("audio_not_used_by_capabilities") }
    }

    static func bytes(_ value: String) throws -> Data {
        guard let data = Data(base64Encoded: value), !data.isEmpty else { throw invalid("nonempty_audio_base64_required") }
        return data
    }
    static func invalid(_ message: String) -> HanlinAppleDeviceServiceError { .invalidRequest("music_understanding_" + message) }
    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys) else { throw invalid("unknown_or_irrelevant_field") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_not_supported") }
    }
}

public struct HanlinMusicUnderstandingCapabilities: Codable, Sendable, Equatable {
    public var apiAvailable: Bool
    public var declaredAnalyses: [HanlinMusicAnalysis]
    public var minimumOSVersion: String
    public var modelReadiness: String
    public var unavailableReason: String?
}

/// A native value can legitimately be infinite (for example silent audio in
/// logarithmic loudness units). Preserve that state without invalid JSON or zero.
public struct HanlinMusicAnalysisScalar: Codable, Sendable, Equatable {
    public enum SpecialValue: String, Codable, Sendable {
        case positiveInfinity = "positive_infinity"
        case negativeInfinity = "negative_infinity"
        case notANumber = "not_a_number"
    }
    public var finiteValue: Double?
    public var specialValue: SpecialValue?

    init(_ value: Double) {
        finiteValue = value.isFinite ? value : nil
        specialValue = value.isNaN ? .notANumber : value == .infinity ? .positiveInfinity : value == -.infinity ? .negativeInfinity : nil
    }
}

/// Preserve exact CMTime fields; seconds is a convenience only when finite.
public struct HanlinMusicAnalysisTime: Codable, Sendable, Equatable {
    public var value: Int64
    public var timescale: Int32
    public var epoch: Int64
    public var flags: UInt32
    public var seconds: Double?
}

public struct HanlinMusicAnalysisRange: Codable, Sendable, Equatable {
    public var start: HanlinMusicAnalysisTime
    public var duration: HanlinMusicAnalysisTime
}

public struct HanlinMusicTimedScalar: Codable, Sendable, Equatable {
    public var time: HanlinMusicAnalysisTime
    public var value: HanlinMusicAnalysisScalar
}

public struct HanlinMusicRangedScalar: Codable, Sendable, Equatable {
    public var range: HanlinMusicAnalysisRange
    public var value: HanlinMusicAnalysisScalar
}

public struct HanlinMusicInstrumentActivity: Codable, Sendable, Equatable {
    public var ranges: [String: [HanlinMusicAnalysisRange]]
    public var activity: [String: [HanlinMusicTimedScalar]]
}

public struct HanlinMusicLoudness: Codable, Sendable, Equatable {
    public var integrated: HanlinMusicTimedScalar
    public var momentary: [HanlinMusicTimedScalar]
    public var shortTerm: [HanlinMusicTimedScalar]
    public var peak: HanlinMusicTimedScalar
}

public struct HanlinMusicRhythm: Codable, Sendable, Equatable {
    public var beats: [HanlinMusicAnalysisTime]
    public var bars: [HanlinMusicAnalysisTime]
    public var beatsPerMinute: HanlinMusicAnalysisScalar?
}

public struct HanlinMusicStructure: Codable, Sendable, Equatable {
    public var sections: [HanlinMusicAnalysisRange]
    public var segments: [HanlinMusicAnalysisRange]
    public var phrases: [HanlinMusicAnalysisRange]
}

public struct HanlinMusicKeyRange: Codable, Sendable, Equatable {
    public var range: HanlinMusicAnalysisRange
    public var tonic: String
    public var mode: String
}

public struct HanlinMusicUnderstandingAnalysisResult: Codable, Sendable, Equatable {
    public var instrumentActivity: HanlinMusicInstrumentActivity?
    public var loudness: HanlinMusicLoudness?
    public var pace: [HanlinMusicRangedScalar]?
    public var rhythm: HanlinMusicRhythm?
    public var structure: HanlinMusicStructure?
    public var key: [HanlinMusicKeyRange]?
}

public struct HanlinMusicUnderstandingResult: Codable, Sendable {
    public var operation: HanlinMusicUnderstandingOperation
    public var capabilities: HanlinMusicUnderstandingCapabilities?
    public var requestedAnalyses: [HanlinMusicAnalysis] = []
    public var result: HanlinMusicUnderstandingAnalysisResult?
    public init(operation: HanlinMusicUnderstandingOperation) { self.operation = operation }
}

public enum HanlinAppleMusicUnderstandingError: Error, LocalizedError, Sendable {
    case frameworkUnavailable
    case protectedContent
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "The public MusicUnderstanding API requires iOS or macOS 27 or later."
        case .protectedContent: "Protected media cannot be supplied to MusicUnderstanding."
        }
    }
}
