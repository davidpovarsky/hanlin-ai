import Foundation

public enum HanlinSpeechOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status", requestAuthorization = "request_authorization"
    case supportedLocales = "supported_locales", availability, assetStatus = "asset_status"
    case reservedLocales = "reserved_locales", reserveLocale = "reserve_locale", releaseLocale = "release_locale"
    case installAssets = "install_assets", endModelRetention = "end_model_retention"
    case transcribeFile = "transcribe_file", detectActivity = "detect_activity"
    case streamFormat = "stream_format", transcribePCM = "transcribe_pcm", detectActivityPCM = "detect_activity_pcm"

    public var requiresAudio: Bool { self == .transcribeFile || self == .detectActivity }
    public var requiresPCM: Bool { self == .transcribePCM || self == .detectActivityPCM }
    public var isPCMOperation: Bool { requiresPCM || self == .streamFormat }
    public var mayChangeSystemState: Bool {
        [.requestAuthorization, .reserveLocale, .releaseLocale, .installAssets, .endModelRetention].contains(self)
    }
    public var requestKeys: Set<String> {
        let analyzer = ["modelRetention", "priority", "ignoresResourceLimits", "audioTrackID"]
        let modern = ["engine", "locale", "contextualStrings", "transcriptionOptions", "reportingOptions", "attributeOptions", "contentHints"]
        let streamingAnalyzer = ["modelRetention", "priority", "ignoresResourceLimits"]
        let keys: [String]
        switch self {
        case .authorizationStatus, .requestAuthorization, .reservedLocales, .endModelRetention: keys = []
        case .supportedLocales: keys = ["engine"]
        case .availability: keys = ["engine", "locale", "companionEngine"]
        case .assetStatus, .installAssets: keys = ["engine", "locale"]
        case .reserveLocale, .releaseLocale: keys = ["locale"]
        case .transcribeFile:
            keys = ["audioBase64", "engine", "locale", "contextualStrings", "taskHint",
                    "requiresOnDeviceRecognition", "addsPunctuation", "reportPartialResults", "includeVoiceAnalytics",
                    "transcriptionOptions", "reportingOptions", "attributeOptions", "contentHints"] + analyzer
        case .detectActivity: keys = ["audioBase64", "sensitivity", "companionEngine", "locale"] + analyzer
        case .streamFormat: keys = ["engine", "locale", "sensitivity", "pcmFormat", "companionEngine"]
        case .transcribePCM: keys = modern + streamingAnalyzer + ["pcmFormat", "chunks"]
        case .detectActivityPCM: keys = ["sensitivity", "pcmFormat", "chunks", "companionEngine", "locale"] + streamingAnalyzer
        }
        return Set(keys + ["operation"])
    }
}

public enum HanlinSpeechEngine: String, Codable, CaseIterable, Sendable {
    case legacy, transcriber, dictation, detector
}
public enum HanlinSpeechTaskHint: String, Codable, CaseIterable, Sendable {
    case unspecified, dictation, search, confirmation
}
public enum HanlinSpeechTranscriptionOption: String, Codable, CaseIterable, Sendable {
    case punctuation, emoji, etiquetteReplacements
}
public enum HanlinSpeechReportingOption: String, Codable, CaseIterable, Sendable {
    case volatileResults, alternativeTranscriptions, fastResults, frequentFinalization
}
public enum HanlinSpeechAttributeOption: String, Codable, CaseIterable, Sendable {
    case audioTimeRange, transcriptionConfidence
}
public enum HanlinSpeechContentHint: String, Codable, CaseIterable, Sendable { case shortForm, farField, atypicalSpeech }
public enum HanlinSpeechModelRetention: String, Codable, CaseIterable, Sendable { case whileInUse, lingering, processLifetime }
public enum HanlinSpeechPriority: String, Codable, CaseIterable, Sendable { case background, utility, userInitiated }
public enum HanlinSpeechSensitivity: String, Codable, CaseIterable, Sendable { case low, medium, high }

public struct HanlinSpeechOperationRequest: Codable, Sendable {
    public var operation: HanlinSpeechOperation
    public var engine: HanlinSpeechEngine?
    public var companionEngine: HanlinSpeechEngine?
    public var locale: String?
    public var audioBase64: String?
    public var pcmFormat: HanlinSoundPCMFormat?
    public var chunks: [HanlinSoundPCMChunk]?
    public var contextualStrings: [String]?
    public var taskHint: HanlinSpeechTaskHint?
    public var requiresOnDeviceRecognition: Bool?
    public var addsPunctuation: Bool?
    public var reportPartialResults: Bool?
    public var includeVoiceAnalytics: Bool?
    public var transcriptionOptions: [HanlinSpeechTranscriptionOption]?
    public var reportingOptions: [HanlinSpeechReportingOption]?
    public var attributeOptions: [HanlinSpeechAttributeOption]?
    public var contentHints: [HanlinSpeechContentHint]?
    public var modelRetention: HanlinSpeechModelRetention?
    public var priority: HanlinSpeechPriority?
    public var ignoresResourceLimits: Bool?
    public var audioTrackID: Int32?
    public var sensitivity: HanlinSpeechSensitivity?

    public init(operation: HanlinSpeechOperation) { self.operation = operation }
    public var effectiveEngine: HanlinSpeechEngine { [.detectActivity, .detectActivityPCM].contains(operation) ? .detector : (engine ?? .transcriber) }

    /// Non-PCM requests reuse the original trusted Media policy. The 32 MiB
    /// metadata allowance preserves the already-qualified legacy file request
    /// with a contextual string larger than the separate 24 MiB PCM wire cap.
    /// All input-kind/count/aggregate byte defaults remain the Media defaults.
    /// Static Swift policy is not Codable and cannot be supplied by request JSON.
    public static let defaultFileInputBudget = HanlinAppleMediaInputBudget(
        maximumRequestOverheadByteCount: 32 * 1_024 * 1_024)

    /// Bounded finite PCM transport entry point. Hosts select this decoder from
    /// the already-admitted operation ID, before allocating/parsing JSON data.
    /// File requests use their separate trusted input policy below.
    public static func decodePCM(_ json: String, externalPCMProvided: Bool = false) throws -> Self {
        guard json.utf8.count <= HanlinAppleSpeechStreamLimits.standard.maximumWireBytes else {
            throw invalid("pcm_wire_byte_limit_exceeded")
        }
        let request = try decodeData(Data(json.utf8), externalAudioProvided: false,
                                     externalPCMProvided: externalPCMProvided)
        guard request.operation.isPCMOperation else { throw invalid("pcm_operation_required") }
        return request
    }

    public static func decode(_ json: String, externalAudioProvided: Bool = false) throws -> Self {
        try decode(json, externalAudioProvided: externalAudioProvided, inputBudget: defaultFileInputBudget)
    }

    public static func decode(_ json: String, externalAudioProvided: Bool = false,
                              inputBudget: HanlinAppleMediaInputBudget) throws -> Self {
        // One external audio input excludes inline audio, so only options remain
        // in that wire request. This decoder never resolves a path or a grant.
        try inputBudget.validateWireByteCount(json.utf8.count, externalInputs: externalAudioProvided)
        return try decodeData(Data(json.utf8), externalAudioProvided: externalAudioProvided,
                              externalPCMProvided: false, inputBudget: inputBudget)
    }

    private static func decodeData(_ data: Data, externalAudioProvided: Bool,
                                   externalPCMProvided: Bool,
                                   inputBudget: HanlinAppleMediaInputBudget = defaultFileInputBudget) throws -> Self {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinSpeechOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        if operation.isPCMOperation && data.count > HanlinAppleSpeechStreamLimits.standard.maximumWireBytes {
            throw invalid("pcm_wire_byte_limit_exceeded")
        }
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw invalid("unexpected_operation_parameter") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_parameter") }
        if let format = object["pcmFormat"] as? [String: Any] {
            try validateObject(format, keys: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        }
        if let chunks = object["chunks"] as? [[String: Any]] {
            for chunk in chunks { try validateObject(chunk, keys: ["framePosition", "frameCount", "planes"]) }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalAudioProvided: externalAudioProvided, externalPCMProvided: externalPCMProvided,
                             inputBudget: inputBudget)
        return request
    }

    public func validate(externalAudioProvided: Bool = false, externalPCMProvided: Bool = false) throws {
        try validate(externalAudioProvided: externalAudioProvided, externalPCMProvided: externalPCMProvided,
                     inputBudget: Self.defaultFileInputBudget)
    }

    public func validate(externalAudioProvided: Bool = false, externalPCMProvided: Bool = false,
                         inputBudget: HanlinAppleMediaInputBudget) throws {
        let fileInlineEncodedByteCount: Int?
        if operation.isPCMOperation { fileInlineEncodedByteCount = nil }
        else { fileInlineEncodedByteCount = try validateFileSourceValues(inputBudget: inputBudget) }
        // Validate PCM bounds before encoding a typed request for the existing
        // strict operation-key check; no native objects or model calls occur.
        if operation.requiresPCM {
            guard !externalAudioProvided else { throw Self.invalid("file_input_not_applicable_to_pcm") }
            if externalPCMProvided {
                guard pcmFormat == nil, chunks == nil else { throw Self.invalid("duplicate_pcm_input") }
            } else {
                guard let pcmFormat, let chunks, !chunks.isEmpty else {
                    throw Self.invalid("pcm_format_and_nonempty_chunks_required")
                }
                var admission = try HanlinAppleSpeechPCMAdmission(format: pcmFormat)
                for chunk in chunks { try admission.admit(chunk) }
            }
        } else if externalPCMProvided { throw Self.invalid("pcm_input_not_applicable") }
        if operation == .streamFormat, let pcmFormat {
            _ = try HanlinAppleSpeechPCMAdmission(format: pcmFormat)
        }
        if operation.isPCMOperation {
            let limit = HanlinAppleSpeechStreamLimits.standard.maximumContextBytes
            var bytes = locale?.utf8.count ?? 0
            guard bytes <= limit, (contextualStrings?.count ?? 0) <= 1_024 else {
                throw Self.invalid("pcm_context_limit_exceeded")
            }
            for value in contextualStrings ?? [] {
                guard value.utf8.count <= limit - bytes else { throw Self.invalid("pcm_context_limit_exceeded") }
                bytes += value.utf8.count
            }
            try Self.unique(transcriptionOptions); try Self.unique(reportingOptions)
            try Self.unique(attributeOptions); try Self.unique(contentHints)
        }
        let encoder = JSONEncoder()
        // Preserve the original PCM encoder exactly. File Base64 slashes are
        // payload bytes, rather than an accidental metadata-escaping charge.
        if !operation.isPCMOperation { encoder.outputFormatting = [.withoutEscapingSlashes] }
        let encoded = try encoder.encode(self)
        if let fileInlineEncodedByteCount {
            try inputBudget.validateSerializedRequestByteCount(encoded.count,
                inlineEncodedByteCount: fileInlineEncodedByteCount)
        }
        if operation.isPCMOperation && encoded.count > HanlinAppleSpeechStreamLimits.standard.maximumWireBytes {
            throw Self.invalid("pcm_wire_byte_limit_exceeded")
        }
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] ?? [:]
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw Self.invalid("unexpected_operation_parameter") }
        if let locale, locale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw Self.invalid("empty_locale") }
        if operation.requiresAudio {
            guard externalAudioProvided != (audioBase64 != nil) else { throw Self.invalid("exactly_one_audio_input_required") }
            if let audioBase64 {
                _ = try Self.fileAudioData(audioBase64, admission: HanlinAppleMediaInputAdmission(budget: inputBudget))
            }
        } else if externalAudioProvided { throw Self.invalid("audio_input_not_applicable") }

        if [.reserveLocale, .releaseLocale, .transcribeFile, .transcribePCM].contains(operation) ||
           ([.assetStatus, .installAssets, .streamFormat].contains(operation) && effectiveEngine != .detector) {
            guard locale != nil else { throw Self.invalid("locale_required") }
        }
        if operation == .supportedLocales && effectiveEngine == .detector { throw Self.invalid("detector_has_no_locale") }
        if [.availability, .assetStatus, .installAssets, .streamFormat].contains(operation) && effectiveEngine == .detector && locale != nil && companionEngine == nil {
            throw Self.invalid("detector_has_no_locale")
        }
        if [.assetStatus, .installAssets].contains(operation) && effectiveEngine == .legacy {
            throw Self.invalid("legacy_assets_managed_by_system")
        }
        if let companionEngine {
            guard effectiveEngine == .detector,
                  [.availability, .streamFormat, .detectActivity, .detectActivityPCM].contains(operation),
                  [.transcriber, .dictation].contains(companionEngine) else {
                throw Self.invalid("companion_requires_detector_and_native_transcriber")
            }
            guard locale != nil else { throw Self.invalid("companion_locale_required") }
        }
        if [.detectActivity, .detectActivityPCM].contains(operation), companionEngine == nil {
            throw HanlinAppleSpeechError.detectorRequiresTranscriber
        }
        if operation.isPCMOperation && effectiveEngine == .legacy { throw Self.invalid("pcm_requires_speech_analyzer") }
        if operation == .streamFormat, effectiveEngine != .detector, sensitivity != nil {
            throw Self.invalid("sensitivity_requires_detector")
        }
        if operation == .transcribeFile || operation == .transcribePCM {
            guard effectiveEngine != .detector else { throw Self.invalid("detector_does_not_transcribe") }
            if let values = contextualStrings, values.contains(where: { $0.isEmpty }) { throw Self.invalid("empty_contextual_string") }
            let legacyKeys: Set<String> = ["taskHint", "requiresOnDeviceRecognition", "addsPunctuation", "reportPartialResults", "includeVoiceAnalytics"]
            let analyzerKeys: Set<String> = ["transcriptionOptions", "reportingOptions", "attributeOptions", "contentHints",
                                              "modelRetention", "priority", "ignoresResourceLimits", "audioTrackID"]
            let incompatible = effectiveEngine == .legacy ? analyzerKeys : legacyKeys
            guard Set(object.keys).isDisjoint(with: incompatible) else { throw Self.invalid("parameter_not_supported_by_engine") }
            if effectiveEngine == .transcriber {
                guard contentHints == nil,
                      Set(transcriptionOptions ?? []).isSubset(of: [.etiquetteReplacements]),
                      Set(reportingOptions ?? []).isSubset(of: [.volatileResults, .alternativeTranscriptions, .fastResults]) else {
                    throw Self.invalid("option_not_supported_by_transcriber")
                }
            }
            if effectiveEngine == .dictation,
               !Set(reportingOptions ?? []).isSubset(of: [.volatileResults, .alternativeTranscriptions, .frequentFinalization]) {
                throw Self.invalid("option_not_supported_by_dictation")
            }
        }
        if let audioTrackID, audioTrackID == 0 { throw Self.invalid("nonzero_audio_track_id_required") }
        try Self.unique(transcriptionOptions); try Self.unique(reportingOptions)
        try Self.unique(attributeOptions); try Self.unique(contentHints)
    }

    /// Bound already-owned file/legacy values before JSONEncoder allocates its
    /// strict-field-validation copy. Count empty strings and option elements;
    /// exact JSON punctuation/escaping is checked after that bounded encoding.
    private func validateFileSourceValues(inputBudget: HanlinAppleMediaInputBudget) throws -> Int {
        try inputBudget.validate()
        guard pcmFormat == nil, chunks == nil else { throw Self.invalid("unexpected_operation_parameter") }
        var overhead = 0
        func add(_ count: Int) throws {
            guard count >= 0, count <= inputBudget.maximumRequestOverheadByteCount - overhead else {
                throw HanlinMediaRequest.invalid("request_overhead_byte_limit_exceeded")
            }
            overhead += count
        }
        func text(_ value: String?) throws { if let value { try add(value.utf8.count) } }
        func strings(_ values: [String]?) throws {
            if let values {
                try add(values.count)
                for value in values { try text(value) }
            }
        }
        func options<T: RawRepresentable>(_ values: [T]?) throws where T.RawValue == String {
            if let values {
                try add(values.count)
                for value in values { try text(value.rawValue) }
            }
        }
        try text(operation.rawValue); try text(engine?.rawValue); try text(companionEngine?.rawValue)
        try text(locale); try strings(contextualStrings); try text(taskHint?.rawValue)
        try options(transcriptionOptions); try options(reportingOptions)
        try options(attributeOptions); try options(contentHints)
        try text(modelRetention?.rawValue); try text(priority?.rawValue); try text(sensitivity?.rawValue)
        guard let audioBase64 else { return 0 }
        try inputBudget.validateInputCount(1)
        let maximum = min(inputBudget.maximumInlineInputByteCount,
            min(inputBudget.maximumTotalInlineInputByteCount, inputBudget.maximumTotalSnapshotByteCount))
        guard audioBase64.utf8.count <= (try HanlinAppleMediaInputBudget.encodedByteCount(for: maximum)) else {
            throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
        }
        return audioBase64.utf8.count
    }

    /// Foundation remains the only Base64 decoder. Actual decoded bytes enforce
    /// padding-sensitive bounds while preserving the original Speech error.
    static func fileAudioData(_ value: String, admission: HanlinAppleMediaInputAdmission) throws -> Data {
        let maximum = try admission.maximumNextReadByteCount(for: .inline)
        guard value.utf8.count <= (try HanlinAppleMediaInputBudget.encodedByteCount(for: maximum)) else {
            throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
        }
        guard let data = Data(base64Encoded: value), !data.isEmpty else { throw invalid("invalid_audio_base64") }
        try admission.validateByteCount(data.count, kind: .inline)
        return data
    }

    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys) else { throw invalid("unexpected_operation_parameter") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_parameter") }
    }

    private static func unique<T: Hashable>(_ values: [T]?) throws {
        if let values, Set(values).count != values.count { throw invalid("duplicate_option") }
    }
    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("speech_" + reason) }
}

public struct HanlinAppleSpeechTimeRange: Codable, Sendable, Equatable {
    public var startSeconds: Double
    public var durationSeconds: Double
    public init(startSeconds: Double, durationSeconds: Double) {
        self.startSeconds = startSeconds; self.durationSeconds = durationSeconds
    }
}
public struct HanlinAppleSpeechWord: Codable, Sendable, Equatable {
    public var text: String
    /// UTF-16 offsets in this transcription's text, matching native NSRange.
    public var utf16Location: Int
    public var utf16Length: Int
    public var confidence: Double?
    public var audioRange: HanlinAppleSpeechTimeRange?
    public var alternatives: [String]
}
public struct HanlinAppleSpeechAlternative: Codable, Sendable, Equatable {
    public var text: String
    public var words: [HanlinAppleSpeechWord]
}
public struct HanlinAppleSpeechTranscriptSegment: Codable, Sendable, Equatable {
    public var text: String
    public var isFinal: Bool
    public var audioRange: HanlinAppleSpeechTimeRange?
    public var finalizationTimeSeconds: Double?
    public var words: [HanlinAppleSpeechWord]
    public var alternatives: [HanlinAppleSpeechAlternative]
}
public struct HanlinAppleSpeechActivity: Codable, Sendable, Equatable {
    public var audioRange: HanlinAppleSpeechTimeRange?
    public var isFinal: Bool
    public var speechDetected: Bool
}
public struct HanlinAppleSpeechAcousticFeature: Codable, Sendable {
    public var frameDurationSeconds: Double
    public var values: [Double]
}
public struct HanlinAppleSpeechMetadata: Codable, Sendable {
    public var speakingRate: Double
    public var averagePauseDurationSeconds: Double
    public var speechStartSeconds: Double
    public var speechDurationSeconds: Double
    public var voiceAnalytics: [String: HanlinAppleSpeechAcousticFeature]?
}
public struct HanlinAppleSpeechProgress: Codable, Sendable {
    public var stage: String
    public var fractionCompleted: Double?
    public var completedUnitCount: Int64?
    public var totalUnitCount: Int64?
    public var transcript: HanlinAppleSpeechTranscriptSegment?
    public var activity: HanlinAppleSpeechActivity?
    public init(stage: String, fractionCompleted: Double? = nil, completedUnitCount: Int64? = nil,
                totalUnitCount: Int64? = nil, transcript: HanlinAppleSpeechTranscriptSegment? = nil,
                activity: HanlinAppleSpeechActivity? = nil) {
        self.stage = stage; self.fractionCompleted = fractionCompleted; self.completedUnitCount = completedUnitCount
        self.totalUnitCount = totalUnitCount; self.transcript = transcript; self.activity = activity
    }
}
public struct HanlinSpeechOperationResult: Codable, Sendable {
    public var operation: HanlinSpeechOperation
    public var engine: HanlinSpeechEngine?
    public var companionEngine: HanlinSpeechEngine?
    public var requestedLocale: String?
    public var effectiveLocale: String?
    public var authorizationStatus: String?
    public var isAvailable: Bool?
    public var supportsOnDeviceRecognition: Bool?
    public var requiresOnDeviceRecognition: Bool?
    public var supportedLocales: [String]?
    public var installedLocales: [String]?
    public var reservedLocales: [String]?
    /// This value is returned by Apple's AssetInventory, never a Hanlin quota.
    public var nativeMaximumReservedLocales: Int?
    public var assetStatus: String?
    public var changed: Bool?
    public var text: String?
    public var segments: [HanlinAppleSpeechTranscriptSegment] = []
    public var activity: [HanlinAppleSpeechActivity] = []
    public var metadata: HanlinAppleSpeechMetadata?
    public var audioDurationSeconds: Double?
    /// The actual native-compatible format; no conversion is performed.
    public var pcmFormat: HanlinSoundPCMFormat?
    public var streamingLimits: HanlinAppleSpeechStreamLimits?
    /// True when Apple's format-independent module returns its documented
    /// wildcard instead of a concrete format. Supply a caller PCM preference.
    public var requiresPCMFormatPreference: Bool?
    /// Detector discovery can report native formats/assets without a companion;
    /// analysis is unavailable until an explicit companion and locale exist.
    public var requiresCompanionTranscriber: Bool?
    public var inputStartFrame: String?
    public var inputEndFrame: String?
    public var inputFrameCount: String?
    public var inputChunkCount: Int?
    public var inputByteCount: Int?
    public var warnings: [String] = []
    public init(operation: HanlinSpeechOperation) { self.operation = operation }
}


/// Explicit transport/retention bounds for modern PCM calls only. These are
/// Hanlin admission limits, not claimed Apple model or hardware limits.
public struct HanlinAppleSpeechStreamLimits: Codable, Sendable, Equatable {
    public var maximumWireBytes: Int
    public var maximumInputBytes: Int
    public var maximumChunkBytes: Int
    public var maximumChunks: Int
    public var maximumContextBytes: Int
    public var maximumResultEvents: Int
    public var maximumResultBytes: Int
    public static let standard = Self(maximumWireBytes: 24 * 1_024 * 1_024,
        maximumInputBytes: 16 * 1_024 * 1_024, maximumChunkBytes: 256 * 1_024,
        maximumChunks: 2_048, maximumContextBytes: 64 * 1_024, maximumResultEvents: 4_096, maximumResultBytes: 4 * 1_024 * 1_024)
}

/// Value-only validation shared by finite requests and native stream admission.
/// A copy can be tested without constructing any native analyzer or model.
struct HanlinAppleSpeechPCMAdmission: Sendable {
    let format: HanlinSoundPCMFormat
    let timescale: Int32
    private(set) var chunkCount = 0
    private(set) var byteCount = 0
    private(set) var frameCount: Int64 = 0
    private(set) var startFrame: Int64?
    private(set) var endFrame: Int64?

    init(format: HanlinSoundPCMFormat) throws {
        try format.validate()
        guard let timescale = Int32(exactly: format.sampleRate), timescale > 0 else {
            throw HanlinSpeechOperationRequest.invalid("pcm_requires_integral_sample_rate_in_int32_range")
        }
        self.format = format; self.timescale = timescale
    }

    mutating func admit(_ chunk: HanlinSoundPCMChunk) throws {
        try chunk.validate(format: format)
        guard let position = chunk.nativeFramePosition, position >= 0,
              endFrame == nil || position == endFrame else {
            throw HanlinSpeechOperationRequest.invalid("pcm_frames_must_be_nonnegative_and_contiguous")
        }
        let limits = HanlinAppleSpeechStreamLimits.standard
        var bytes = 0
        for plane in chunk.planes {
            guard plane.count <= limits.maximumChunkBytes - bytes else {
                throw HanlinSpeechOperationRequest.invalid("pcm_chunk_byte_limit_exceeded")
            }
            bytes += plane.count
        }
        guard chunkCount < limits.maximumChunks else {
            throw HanlinSpeechOperationRequest.invalid("pcm_chunk_count_limit_exceeded")
        }
        guard bytes <= limits.maximumInputBytes - byteCount else {
            throw HanlinSpeechOperationRequest.invalid("pcm_input_byte_limit_exceeded")
        }
        let total = frameCount.addingReportingOverflow(Int64(chunk.frameCount))
        guard !total.overflow else { throw HanlinSpeechOperationRequest.invalid("pcm_frame_count_overflow") }
        if startFrame == nil { startFrame = position }
        endFrame = position + Int64(chunk.frameCount)
        frameCount = total.partialValue; chunkCount += 1; byteCount += bytes
    }
}
