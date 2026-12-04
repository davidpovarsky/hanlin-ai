import Foundation

public enum HanlinScreenCaptureOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, status, stop, cancel
    case requestSelection = "request_selection"
    case captureFrame = "capture_frame"
    case recognizeText = "recognize_text"
    case startRecording = "start_recording"
    case stopRecording = "stop_recording"
    case startBuffering = "start_buffering"
    case stopBuffering = "stop_buffering"
    case exportClip = "export_clip"

    public var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .requestSelection: ["operation", "backend", "source", "samplingIntervalSeconds", "maximumPixelCount",
            "width", "height", "capturesAudio", "showsMicrophoneControl", "allowsBackgroundCapture"]
        case .status: ["operation", "sessionID"]
        case .captureFrame: ["operation", "sessionID", "previousFrameSHA256"]
        case .recognizeText: ["operation", "sessionID", "recognitionLanguages", "recognitionLevel", "usesLanguageCorrection"]
        case .startRecording: ["operation", "sessionID", "typeIdentifier", "videoCodec", "mixesAudioWithMicrophone"]
        case .exportClip: ["operation", "sessionID", "durationSeconds"]
        case .stop, .cancel, .stopRecording, .startBuffering, .stopBuffering: ["operation", "sessionID"]
        }
    }
}

public enum HanlinScreenCaptureBackend: String, Codable, CaseIterable, Sendable { case automatic, screenCaptureKit, replayKit }
public enum HanlinScreenCaptureSource: String, Codable, CaseIterable, Sendable { case fullDisplay, currentApplication }
public enum HanlinScreenCapturePhase: String, Codable, Sendable {
    case idle, selecting, starting, capturing, stopping, stopped, cancelled, failed
    case cancellingSelection
}
public enum HanlinScreenCaptureOutputPhase: String, Codable, Sendable { case inactive, starting, active, stopping, failed }

/// Resource grants and owner identity are supplied by the existing host. They
/// are deliberately absent from this client-controlled JSON request.
public struct HanlinScreenCaptureRequest: Codable, Sendable {
    public var operation: HanlinScreenCaptureOperation
    public var sessionID: UUID?
    public var backend: HanlinScreenCaptureBackend?
    public var source: HanlinScreenCaptureSource?
    public var samplingIntervalSeconds: Double?
    public var maximumPixelCount: Int?
    public var width: Int?
    public var height: Int?
    public var capturesAudio: Bool?
    public var showsMicrophoneControl: Bool?
    public var allowsBackgroundCapture: Bool?
    public var previousFrameSHA256: String?
    public var recognitionLanguages: [String]?
    public var recognitionLevel: HanlinAppleVisionRecognitionLevel?
    public var usesLanguageCorrection: Bool?
    public var typeIdentifier: String?
    public var videoCodec: String?
    public var mixesAudioWithMicrophone: Bool?
    public var durationSeconds: Double?

    public init(operation: HanlinScreenCaptureOperation, sessionID: UUID? = nil) {
        self.operation = operation; self.sessionID = sessionID
    }
    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }
    public static func decode(_ json: String, inputBudget: HanlinAppleScreenCaptureInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinScreenCaptureOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        try inputBudget.validateRawValues(object)
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate(inputBudget: inputBudget); return result
    }
    public func validate() throws {
        try validate(inputBudget: .standard)
    }
    public func validate(inputBudget: HanlinAppleScreenCaptureInputBudget) throws {
        try inputBudget.validateRequestValues(self)
        try Self.validateObject(JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:],
                                keys: operation.requestKeys)
        if ![.capabilities, .requestSelection, .status].contains(operation), sessionID == nil {
            throw Self.invalid("session_id_required")
        }
        if let samplingIntervalSeconds, !samplingIntervalSeconds.isFinite || samplingIntervalSeconds < 0 {
            throw Self.invalid("finite_nonnegative_sampling_interval_required")
        }
        if let maximumPixelCount, maximumPixelCount < 1 { throw Self.invalid("positive_pixel_budget_required") }
        guard (width == nil) == (height == nil) else { throw Self.invalid("width_and_height_must_be_paired") }
        if let width, let height {
            guard width > 0, height > 0, !width.multipliedReportingOverflow(by: height).overflow else {
                throw Self.invalid("positive_nonoverflowing_dimensions_required")
            }
            if let maximumPixelCount, width * height > maximumPixelCount { throw Self.invalid("dimensions_exceed_pixel_budget") }
        }
        if let previousFrameSHA256 {
            guard previousFrameSHA256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else {
                throw Self.invalid("canonical_sha256_required")
            }
        }
        if let recognitionLanguages, recognitionLanguages.isEmpty || Set(recognitionLanguages).count != recognitionLanguages.count
            || recognitionLanguages.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            throw Self.invalid("nonempty_recognition_languages_required")
        }
        if typeIdentifier?.isEmpty == true || videoCodec?.isEmpty == true { throw Self.invalid("empty_recording_format") }
        if operation == .exportClip {
            guard let durationSeconds, durationSeconds.isFinite, durationSeconds > 0, durationSeconds <= 15 else {
                throw Self.invalid("native_clip_duration_must_be_greater_than_zero_and_at_most_15_seconds")
            }
        }
        if backend == .replayKit {
            guard source == .currentApplication else { throw Self.invalid("replaykit_fallback_is_current_application_only") }
            guard allowsBackgroundCapture != true, capturesAudio != true, showsMicrophoneControl != true,
                  width == nil, height == nil else {
                throw Self.invalid("replaykit_fallback_supports_foreground_video_frames_only")
            }
        }
        if operation == .requestSelection, source == nil { throw Self.invalid("explicit_source_required") }
    }
    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("screen_capture_" + reason) }
    private static func validateObject(_ value: [String: Any], keys: Set<String>) throws {
        guard Set(value.keys).isSubset(of: keys), !value.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unknown_null_or_inapplicable_field")
        }
    }
}

public struct HanlinScreenCaptureCapabilities: Codable, Sendable {
    public var screenCaptureKitCompiled: Bool
    public var screenCaptureKitAvailable: Bool
    public var replayKitAvailable: Bool
    public var simulator: Bool
    public var preferredBackend: HanlinScreenCaptureBackend
    public var recordingTypeIdentifiers: [String]
    public var recordingVideoCodecs: [String]
    public var maximumNativeClipSeconds: Double?
    public var backgroundModes: [String]
    public var limitations: [String]
}

public struct HanlinScreenCaptureFrameStatistics: Codable, Sendable {
    public var accepted: UInt64 = 0
    public var dropped: UInt64 = 0
    public var retainedFrames: Int = 0
    public var retainedBytes: Int = 0
    public var latestPixelWidth: Int?
    public var latestPixelHeight: Int?
    public var latestOrientation: Int?
    public var lastDropReason: String?
}

public struct HanlinScreenCaptureStatus: Codable, Sendable {
    public var sessionID: UUID?
    public var phase: HanlinScreenCapturePhase = .idle
    public var backend: HanlinScreenCaptureBackend?
    public var source: HanlinScreenCaptureSource?
    public var microphoneEnabled = false
    public var capturesAudio = false
    public var allowsBackgroundCapture = false
    public var recording: HanlinScreenCaptureOutputPhase = .inactive
    public var buffering: HanlinScreenCaptureOutputPhase = .inactive
    public var elapsedSeconds: Double = 0
    public var recordingDurationSeconds: Double?
    public var recordingBytes: Int?
    public var frames = HanlinScreenCaptureFrameStatistics()
    public var lastError: String?
    public var warnings: [String] = []
    public init() {}
}

public struct HanlinScreenCaptureFrame: Codable, Sendable {
    public var artifact: HanlinAppleImageArtifact
    public var sequence: UInt64
    /// Exact native CMTime numerator; no rounding through a JSON binary64 number.
    public var presentationTimeValue: String
    public var presentationTimeScale: Int32
    public var sourceOrientation: Int
    public var sha256: String
    public var changedFromPrevious: Bool?
}

public struct HanlinScreenCaptureRecording: Codable, Sendable {
    public var fileURL: String
    public var typeIdentifier: String
    public var mimeType: String?
    public var byteCount: Int
    public var durationSeconds: Double
    /// Optional for decoding older receipts. Native writers now fingerprint the
    /// completed staging file before its acknowledged exclusive publication.
    public var sha256: String?
}

public struct HanlinScreenCaptureResult: Codable, Sendable {
    public var operation: HanlinScreenCaptureOperation
    public var status: HanlinScreenCaptureStatus
    public var capabilities: HanlinScreenCaptureCapabilities?
    public var frame: HanlinScreenCaptureFrame?
    public var recognition: HanlinVisionOperationResult?
    public var recording: HanlinScreenCaptureRecording?
    public init(operation: HanlinScreenCaptureOperation, status: HanlinScreenCaptureStatus) {
        self.operation = operation; self.status = status
    }
}
