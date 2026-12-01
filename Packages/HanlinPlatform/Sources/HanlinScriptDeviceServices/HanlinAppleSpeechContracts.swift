import Foundation

public enum HanlinSpeechOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status", requestAuthorization = "request_authorization"
    case supportedLocales = "supported_locales", availability, assetStatus = "asset_status"
    case reservedLocales = "reserved_locales", reserveLocale = "reserve_locale", releaseLocale = "release_locale"
    case installAssets = "install_assets", endModelRetention = "end_model_retention"
    case transcribeFile = "transcribe_file", detectActivity = "detect_activity"

    public var requiresAudio: Bool { self == .transcribeFile || self == .detectActivity }
    public var mayChangeSystemState: Bool {
        [.requestAuthorization, .reserveLocale, .releaseLocale, .installAssets, .endModelRetention].contains(self)
    }
    public var requestKeys: Set<String> {
        let analyzer = ["modelRetention", "priority", "ignoresResourceLimits", "audioTrackID"]
        let keys: [String]
        switch self {
        case .authorizationStatus, .requestAuthorization, .reservedLocales, .endModelRetention: keys = []
        case .supportedLocales: keys = ["engine"]
        case .availability: keys = ["engine", "locale"]
        case .assetStatus, .installAssets: keys = ["engine", "locale"]
        case .reserveLocale, .releaseLocale: keys = ["locale"]
        case .transcribeFile:
            keys = ["audioBase64", "engine", "locale", "contextualStrings", "taskHint",
                    "requiresOnDeviceRecognition", "addsPunctuation", "reportPartialResults", "includeVoiceAnalytics",
                    "transcriptionOptions", "reportingOptions", "attributeOptions", "contentHints"] + analyzer
        case .detectActivity: keys = ["audioBase64", "sensitivity"] + analyzer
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
    public var locale: String?
    public var audioBase64: String?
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
    public var effectiveEngine: HanlinSpeechEngine { operation == .detectActivity ? .detector : (engine ?? .transcriber) }

    public static func decode(_ json: String, externalAudioProvided: Bool = false) throws -> Self {
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinSpeechOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw invalid("unexpected_operation_parameter") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_parameter") }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalAudioProvided: externalAudioProvided)
        return request
    }

    public func validate(externalAudioProvided: Bool = false) throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw Self.invalid("unexpected_operation_parameter") }
        if let locale, locale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw Self.invalid("empty_locale") }
        if operation.requiresAudio {
            guard externalAudioProvided != (audioBase64 != nil) else { throw Self.invalid("exactly_one_audio_input_required") }
            if let audioBase64, Data(base64Encoded: audioBase64)?.isEmpty != false { throw Self.invalid("invalid_audio_base64") }
        } else if externalAudioProvided { throw Self.invalid("audio_input_not_applicable") }

        if [.reserveLocale, .releaseLocale, .transcribeFile].contains(operation) ||
           ([.assetStatus, .installAssets].contains(operation) && effectiveEngine != .detector) {
            guard locale != nil else { throw Self.invalid("locale_required") }
        }
        if operation == .supportedLocales && effectiveEngine == .detector { throw Self.invalid("detector_has_no_locale") }
        if [.availability, .assetStatus, .installAssets].contains(operation) && effectiveEngine == .detector && locale != nil {
            throw Self.invalid("detector_has_no_locale")
        }
        if [.assetStatus, .installAssets].contains(operation) && effectiveEngine == .legacy {
            throw Self.invalid("legacy_assets_managed_by_system")
        }
        if operation == .transcribeFile {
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
    public var warnings: [String] = []
    public init(operation: HanlinSpeechOperation) { self.operation = operation }
}
