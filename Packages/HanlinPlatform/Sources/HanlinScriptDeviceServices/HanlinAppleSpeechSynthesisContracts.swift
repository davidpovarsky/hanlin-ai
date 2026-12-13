import Foundation

public enum HanlinSpeechSynthesisOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, voices, synthesize

    var allowedKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .voices: ["operation", "language"]
        case .synthesize:
            ["operation", "text", "language", "voiceIdentifier", "rate", "pitchMultiplier", "volume",
             "outputMode", "container", "maximumOutputBytes", "maximumAudioSeconds", "timeoutSeconds"]
        }
    }
}

public enum HanlinSpeechSynthesisContainer: String, Codable, CaseIterable, Sendable {
    case caf, wav
}

/// File authority is provided only by the original host's typed outputURL.
/// Neither a path nor a serialized grant is accepted in this request.
public struct HanlinSpeechSynthesisRequest: Codable, Sendable {
    public static let maximumTextUTF16Count = 10_000
    public static let maximumTextUTF8Count = 40_000
    public static let outputByteLimit = 32 * 1024 * 1024
    public static let audioSecondsLimit: Double = 120
    public static let timeoutSecondsLimit: Double = 120

    public var operation: HanlinSpeechSynthesisOperation
    public var text: String?
    public var language: String?
    public var voiceIdentifier: String?
    public var rate: Float?
    public var pitchMultiplier: Float?
    public var volume: Float?
    public var outputMode: HanlinMediaOutputMode?
    public var container: HanlinSpeechSynthesisContainer?
    public var maximumOutputBytes: Int?
    public var maximumAudioSeconds: Double?
    public var timeoutSeconds: Double?

    public init(operation: HanlinSpeechSynthesisOperation) { self.operation = operation }
    public var effectiveOutputMode: HanlinMediaOutputMode { outputMode ?? .inline }
    public var effectiveContainer: HanlinSpeechSynthesisContainer { container ?? .caf }
    public var effectiveMaximumOutputBytes: Int { maximumOutputBytes ?? 16 * 1024 * 1024 }
    public var effectiveMaximumAudioSeconds: Double { maximumAudioSeconds ?? 60 }
    public var effectiveTimeoutSeconds: Double { timeoutSeconds ?? 60 }

    public static func decode(_ json: String) throws -> Self {
        guard let data = json.data(using: .utf8), data.count <= 262_144,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinSpeechSynthesisOperation(rawValue: raw) else {
            throw invalid("object_with_known_operation_required")
        }
        guard Set(object.keys).isSubset(of: operation.allowedKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unexpected_or_null_parameter")
        }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate()
        return result
    }

    public func validate() throws {
        // Direct Swift calls obey the same operation-specific contract as JSON.
        guard let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any],
              Set(object.keys).isSubset(of: operation.allowedKeys) else {
            throw Self.invalid("parameter_not_supported_by_operation")
        }
        if let language {
            guard !language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  language.utf8.count <= 128 else { throw Self.invalid("bounded_native_language_required") }
        }
        if let voiceIdentifier {
            guard !voiceIdentifier.isEmpty, voiceIdentifier.utf8.count <= 512 else {
                throw Self.invalid("bounded_native_voice_identifier_required")
            }
        }
        guard language == nil || voiceIdentifier == nil else {
            throw Self.invalid("choose_language_or_voice_identifier")
        }
        if operation == .synthesize {
            guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  text.utf16.count <= Self.maximumTextUTF16Count,
                  text.utf8.count <= Self.maximumTextUTF8Count else {
                throw Self.invalid("nonempty_bounded_plain_text_required")
            }
        }
        if let rate, !rate.isFinite || !(0...1).contains(rate) {
            throw Self.invalid("rate_outside_native_contract")
        }
        if let pitchMultiplier, !pitchMultiplier.isFinite || !(0.5...2).contains(pitchMultiplier) {
            throw Self.invalid("pitch_multiplier_outside_native_range")
        }
        if let volume, !volume.isFinite || !(0...1).contains(volume) {
            throw Self.invalid("volume_outside_native_range")
        }
        if let maximumOutputBytes, !(1...Self.outputByteLimit).contains(maximumOutputBytes) {
            throw Self.invalid("output_byte_limit_out_of_range")
        }
        if let maximumAudioSeconds,
           !maximumAudioSeconds.isFinite || !(0.01...Self.audioSecondsLimit).contains(maximumAudioSeconds) {
            throw Self.invalid("audio_duration_limit_out_of_range")
        }
        if let timeoutSeconds,
           !timeoutSeconds.isFinite || !(0.01...Self.timeoutSecondsLimit).contains(timeoutSeconds) {
            throw Self.invalid("timeout_out_of_range")
        }
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        .invalidRequest("speech_synthesis_" + reason)
    }
}

public struct HanlinSpeechSynthesisCapabilities: Codable, Sendable {
    public var minimumRate: Float
    public var maximumRate: Float
    public var defaultRate: Float
    public var containers: [HanlinSpeechSynthesisContainer] = HanlinSpeechSynthesisContainer.allCases
    public var maximumTextUTF16Count: Int = HanlinSpeechSynthesisRequest.maximumTextUTF16Count
    public var maximumTextUTF8Count: Int = HanlinSpeechSynthesisRequest.maximumTextUTF8Count
    public var maximumOutputBytes: Int = HanlinSpeechSynthesisRequest.outputByteLimit
    public var maximumAudioSeconds: Double = HanlinSpeechSynthesisRequest.audioSecondsLimit
    public var maximumTimeoutSeconds: Double = HanlinSpeechSynthesisRequest.timeoutSecondsLimit
    public var voicePolicy: String = "installedNonPersonalVoices"
    public var downloadsVoicesImplicitly: Bool = false
}

public struct HanlinSpeechSynthesisVoice: Codable, Sendable, Equatable {
    public var identifier: String
    public var language: String
    public var name: String
    public var quality: String
    public var qualityRawValue: Int
    public var gender: String
    public var genderRawValue: Int
    public var isNoveltyVoice: Bool
}

public struct HanlinSpeechSynthesisAudioFormat: Codable, Sendable, Equatable {
    public var sampleRate: Double
    public var channelCount: UInt32
    public var commonFormat: String
    public var interleaved: Bool
    public var formatID: UInt32
    public var formatFlags: UInt32
    public var bitsPerChannel: UInt32
    public var bytesPerFrame: UInt32
}

public struct HanlinSpeechSynthesisReceipt: Codable, Sendable {
    public var committed: Bool
    public var outputMode: HanlinMediaOutputMode
    public var container: HanlinSpeechSynthesisContainer
    public var contentType: String
    public var fileExtension: String
    public var byteCount: String
    public var sha256: String
    public var frameCount: String
    public var pcmByteCount: String
    /// Derived from the exact native frame count and native sample rate below.
    public var durationSeconds: Double
    public var format: HanlinSpeechSynthesisAudioFormat
    public var inputPCMFormat: HanlinSpeechSynthesisAudioFormat
    public var rate: Float
    public var pitchMultiplier: Float
    public var volume: Float
    public var data: Data?
}

public struct HanlinSpeechSynthesisProgress: Codable, Sendable {
    public var stage: String
    public var frameCount: String?
    public var pcmByteCount: String?
    public var audioSeconds: Double?
    public init(stage: String, frameCount: String? = nil, pcmByteCount: String? = nil,
                audioSeconds: Double? = nil) {
        self.stage = stage; self.frameCount = frameCount; self.pcmByteCount = pcmByteCount
        self.audioSeconds = audioSeconds
    }
}

public struct HanlinSpeechSynthesisResult: Codable, Sendable {
    public var operation: HanlinSpeechSynthesisOperation
    public var capabilities: HanlinSpeechSynthesisCapabilities?
    public var voices: [HanlinSpeechSynthesisVoice] = []
    public var voice: HanlinSpeechSynthesisVoice?
    public var output: HanlinSpeechSynthesisReceipt?
    public init(operation: HanlinSpeechSynthesisOperation) { self.operation = operation }
}

public enum HanlinAppleSpeechSynthesisError: Error, Sendable, Equatable, LocalizedError {
    case frameworkUnavailable
    case voiceUnavailable(String)
    case personalVoiceRequiresOriginalHostGrant
    case nonPCMBuffer, nativeFormatChanged, emptyNativeSynthesis, nativeFileMismatch
    case outputLimitExceeded, audioDurationLimitExceeded, timedOut
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "Apple buffer speech synthesis requires the native AVFoundation runtime."
        case .voiceUnavailable(let value): "The requested native speech voice is not installed or available: \(value)."
        case .personalVoiceRequiresOriginalHostGrant: "Personal voices require an explicit original host UI grant and are not admitted by this API."
        case .nonPCMBuffer: "Apple returned a synthesis buffer that is not PCM audio."
        case .nativeFormatChanged: "Apple changed the PCM format during one synthesis request."
        case .emptyNativeSynthesis: "Apple finished synthesis without producing audio frames."
        case .nativeFileMismatch: "The native audio file does not match the completed PCM frame receipt."
        case .outputLimitExceeded: "The synthesized output exceeds the requested byte limit."
        case .audioDurationLimitExceeded: "The synthesized audio exceeds the requested duration limit."
        case .timedOut: "Native speech voice discovery or synthesis exceeded the requested deadline."
        }
    }
}
