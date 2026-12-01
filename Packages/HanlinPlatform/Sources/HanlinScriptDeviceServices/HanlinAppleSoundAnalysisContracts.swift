import Foundation

public enum HanlinSoundAnalysisOperation: String, Codable, CaseIterable, Sendable {
    case classifierInfo = "classifier_info", analyzeFile = "analyze_file", analyzePCM = "analyze_pcm"
    public var requestKeys: Set<String> {
        let configuration: Set<String> = ["operation", "classifier", "windowDurationSeconds", "overlapFactor"]
        let results: Set<String> = ["identifiers", "minimumConfidence", "maximumClassificationsPerWindow", "includeWindows"]
        switch self {
        case .classifierInfo: return configuration
        case .analyzeFile: return configuration.union(results).union(["audioBase64"])
        case .analyzePCM: return configuration.union(results).union(["pcmFormat", "chunks"])
        }
    }
}
public enum HanlinSoundClassifier: String, Codable, CaseIterable, Sendable { case version1 }
public enum HanlinSoundPCMCommonFormat: String, Codable, CaseIterable, Sendable {
    case float32, float64, int16, int32
    var bytesPerSample: Int { switch self { case .float64: 8; case .int16: 2; case .float32, .int32: 4 } }
}

/// Uncompressed little-endian PCM in the native Apple sample representations.
public struct HanlinSoundPCMFormat: Codable, Sendable, Equatable {
    public var sampleRate: Double
    public var channelCount: Int
    public var commonFormat: HanlinSoundPCMCommonFormat
    public var interleaved: Bool
    public init(sampleRate: Double, channelCount: Int, commonFormat: HanlinSoundPCMCommonFormat = .float32,
                interleaved: Bool = false) {
        self.sampleRate = sampleRate; self.channelCount = channelCount
        self.commonFormat = commonFormat; self.interleaved = interleaved
    }
    public func validate() throws {
        guard sampleRate.isFinite, sampleRate > 0, channelCount > 0, channelCount <= Int(UInt32.max) else {
            throw HanlinSoundAnalysisRequest.invalid("invalid_native_pcm_format")
        }
    }
}

/// A call-owned sample buffer. Frame positions use decimal strings on the wire
/// so every Int64 frame position survives JavaScript/JSON without rounding.
public struct HanlinSoundPCMChunk: Codable, Sendable, Equatable {
    public var framePosition: String
    public var frameCount: Int
    public var planes: [Data]
    public init(framePosition: Int64, frameCount: Int, planes: [Data]) {
        self.framePosition = String(framePosition); self.frameCount = frameCount; self.planes = planes
    }
    public var nativeFramePosition: Int64? { Int64(framePosition) }
    public func validate(format: HanlinSoundPCMFormat) throws {
        try format.validate()
        guard let position = nativeFramePosition, String(position) == framePosition,
              frameCount > 0, frameCount <= Int(UInt32.max),
              !position.addingReportingOverflow(Int64(frameCount)).overflow else {
            throw HanlinSoundAnalysisRequest.invalid("invalid_native_frame_range")
        }
        let samples = frameCount.multipliedReportingOverflow(by: format.interleaved ? format.channelCount : 1)
        let bytes = samples.partialValue.multipliedReportingOverflow(by: format.commonFormat.bytesPerSample)
        guard !samples.overflow, !bytes.overflow, bytes.partialValue <= Int(UInt32.max),
              planes.count == (format.interleaved ? 1 : format.channelCount),
              planes.allSatisfy({ $0.count == bytes.partialValue }) else {
            throw HanlinSoundAnalysisRequest.invalid("pcm_bytes_must_match_native_buffer_layout")
        }
    }
}

public struct HanlinSoundAnalysisRequest: Codable, Sendable {
    public var operation: HanlinSoundAnalysisOperation
    public var classifier: HanlinSoundClassifier?
    public var windowDurationSeconds: Double?
    public var overlapFactor: Double?
    public var identifiers: [String]?
    public var minimumConfidence: Double?
    public var maximumClassificationsPerWindow: Int?
    public var includeWindows: Bool?
    public var audioBase64: String?
    public var pcmFormat: HanlinSoundPCMFormat?
    public var chunks: [HanlinSoundPCMChunk]?
    public init(operation: HanlinSoundAnalysisOperation) { self.operation = operation }

    public static func decode(_ json: String, externalAudioProvided: Bool = false) throws -> Self {
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinSoundAnalysisOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        if let format = object["pcmFormat"] as? [String: Any] {
            try validateObject(format, keys: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        }
        if let chunks = object["chunks"] as? [[String: Any]] {
            for chunk in chunks { try validateObject(chunk, keys: ["framePosition", "frameCount", "planes"]) }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalAudioProvided: externalAudioProvided)
        return request
    }

    public func validate(externalAudioProvided: Bool = false, externalPCMProvided: Bool = false) throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw Self.invalid("unexpected_operation_parameter") }
        if let duration = windowDurationSeconds, !duration.isFinite || duration <= 0 { throw Self.invalid("invalid_window_duration") }
        // The installed SDK27 header specifies [0,1), despite web prose showing
        // a closed upper endpoint. 1 would have no advancing analysis window.
        if let overlapFactor, !overlapFactor.isFinite || overlapFactor < 0 || overlapFactor >= 1 {
            throw Self.invalid("overlap_factor_must_be_in_native_half_open_range")
        }
        if let minimumConfidence, !minimumConfidence.isFinite || !(0...1).contains(minimumConfidence) { throw Self.invalid("invalid_confidence") }
        if let maximumClassificationsPerWindow, maximumClassificationsPerWindow < 0 { throw Self.invalid("negative_classification_count") }
        if let identifiers, identifiers.contains(where: \.isEmpty) { throw Self.invalid("empty_classification_identifier") }
        switch operation {
        case .classifierInfo:
            guard !externalAudioProvided, !externalPCMProvided else { throw Self.invalid("audio_not_applicable") }
        case .analyzeFile:
            guard !externalPCMProvided, externalAudioProvided != (audioBase64 != nil) else { throw Self.invalid("exactly_one_audio_input_required") }
            if let audioBase64, Data(base64Encoded: audioBase64)?.isEmpty != false { throw Self.invalid("invalid_audio_base64") }
        case .analyzePCM:
            guard !externalAudioProvided else { throw Self.invalid("file_not_applicable_to_pcm") }
            if externalPCMProvided {
                guard pcmFormat == nil, chunks == nil else { throw Self.invalid("duplicate_pcm_input") }
            } else {
                guard let pcmFormat, let chunks else { throw Self.invalid("pcm_format_and_chunks_required") }
                try pcmFormat.validate()
                var previous: Int64?
                for chunk in chunks {
                    try chunk.validate(format: pcmFormat)
                    let position = chunk.nativeFramePosition!
                    if let previous, position <= previous { throw Self.invalid("frame_positions_must_increase") }
                    previous = position
                }
            }
        }
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("sound_analysis_" + reason) }
    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys) else { throw invalid("unexpected_operation_parameter") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_parameter") }
    }
}

/// Exact native CMTime values plus convenient numeric seconds. Int64 fields use
/// decimal strings for lossless JSON transport across every consumer.
public struct HanlinAppleSoundTime: Codable, Sendable, Equatable {
    public var value: String
    public var timescale: Int32
    public var epoch: String
    public var flags: UInt32
    public var seconds: Double
}
public struct HanlinAppleSoundTimeRange: Codable, Sendable, Equatable {
    public var start: HanlinAppleSoundTime
    public var duration: HanlinAppleSoundTime
}
public struct HanlinAppleSoundWindowConstraint: Codable, Sendable {
    public var kind: String
    public var enumeratedDurations: [HanlinAppleSoundTime] = []
    public var durationRange: HanlinAppleSoundTimeRange?
}
public struct HanlinAppleSoundClassifierInfo: Codable, Sendable {
    public var classifier: HanlinSoundClassifier
    public var nativeClassifierIdentifier: String
    public var knownClassifications: [String]
    public var windowDuration: HanlinAppleSoundTime
    public var windowDurationConstraint: HanlinAppleSoundWindowConstraint
    public var overlapFactor: Double
}
public struct HanlinAppleSoundClassification: Codable, Sendable, Equatable {
    public var identifier: String
    public var confidence: Double
}
public struct HanlinAppleSoundWindow: Codable, Sendable, Equatable {
    public var timeRange: HanlinAppleSoundTimeRange
    public var classifications: [HanlinAppleSoundClassification]
}
public struct HanlinAppleSoundFailure: Codable, Sendable {
    public var domain: String
    public var code: Int
    public var description: String
}
public struct HanlinAppleSoundProgress: Codable, Sendable {
    public var stage: String
    public var observedWindowCount: Int?
    public var window: HanlinAppleSoundWindow?
    public init(stage: String, observedWindowCount: Int? = nil, window: HanlinAppleSoundWindow? = nil) {
        self.stage = stage; self.observedWindowCount = observedWindowCount; self.window = window
    }
}
public struct HanlinSoundAnalysisResult: Codable, Sendable {
    public var operation: HanlinSoundAnalysisOperation
    public var completionStatus: String = "completed"
    public var failure: HanlinAppleSoundFailure?
    public var classifierInfo: HanlinAppleSoundClassifierInfo?
    public var observedWindowCount: Int = 0
    public var windows: [HanlinAppleSoundWindow] = []
    public var windowsIncluded: Bool = true
    public var inputPCMFormat: HanlinSoundPCMFormat?
    public var inputFrameCount: String?
    public var inputDiscontinuityCount: Int?
    public var warnings: [String] = []
    public init(operation: HanlinSoundAnalysisOperation) { self.operation = operation }
}

public enum HanlinAppleSoundAnalysisError: Error, LocalizedError, Sendable {
    case frameworkUnavailable, invalidNativeTime, invalidNativeResult, analysisStoppedBeforeEOF
    case nativePCMFormatUnavailable, nativePCMAllocationFailed, nativePCMLayoutMismatch
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "sound_analysis_framework_unavailable"
        case .invalidNativeTime: "sound_analysis_invalid_native_time"
        case .invalidNativeResult: "sound_analysis_invalid_native_result"
        case .analysisStoppedBeforeEOF: "sound_analysis_stopped_before_end_of_file"
        case .nativePCMFormatUnavailable: "sound_analysis_native_pcm_format_unavailable"
        case .nativePCMAllocationFailed: "sound_analysis_native_pcm_allocation_failed"
        case .nativePCMLayoutMismatch: "sound_analysis_native_pcm_layout_mismatch"
        }
    }
}
