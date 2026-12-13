import Foundation

/// Explicit file conversion on the original Media service. These operations do
/// not change Speech/SoundAnalysis PCM contracts or the original Media enum.
public enum HanlinMediaAudioConversionOperation: String, Codable, CaseIterable, Sendable {
    case capabilities = "audio_conversion_capabilities"
    case convertAudio = "convert_audio"

    public var requestKeys: Set<String> {
        let common: Set<String> = ["operation", "inputBase64", "targetFormat", "container",
            "channelMap", "downmix", "dither", "quality", "algorithm"]
        return self == .convertAudio ? common.union(["outputMode"]) : common
    }
}

public enum HanlinMediaAudioContainer: String, Codable, CaseIterable, Sendable { case wav, caf }
public enum HanlinMediaAudioQuality: String, Codable, CaseIterable, Sendable {
    case minimum, low, medium, high, maximum
}
public enum HanlinMediaAudioAlgorithm: String, Codable, CaseIterable, Sendable {
    case normal, mastering, minimumPhase
}

/// Trusted Swift policy, not Codable and never admitted from request JSON.
/// These are Hanlin resource bounds, not claims about Apple's supported formats.
public struct HanlinMediaAudioConversionLimits: Sendable {
    public let maximumFileOutputByteCount: Int
    public let maximumInlineOutputByteCount: Int
    public let maximumInputFrameCount: Int64
    public let maximumOutputFrameCount: Int64
    public let maximumDurationSeconds: Double
    public let timeoutSeconds: Double
    public let bufferFrameCount: Int

    public init(maximumFileOutputByteCount: Int = 1_073_741_824,
                maximumInlineOutputByteCount: Int = 33_554_432,
                maximumInputFrameCount: Int64 = 1_000_000_000,
                maximumOutputFrameCount: Int64 = 1_000_000_000,
                maximumDurationSeconds: Double = 7_200,
                timeoutSeconds: Double = 600, bufferFrameCount: Int = 8_192) {
        self.maximumFileOutputByteCount = maximumFileOutputByteCount
        self.maximumInlineOutputByteCount = maximumInlineOutputByteCount
        self.maximumInputFrameCount = maximumInputFrameCount
        self.maximumOutputFrameCount = maximumOutputFrameCount
        self.maximumDurationSeconds = maximumDurationSeconds
        self.timeoutSeconds = timeoutSeconds
        self.bufferFrameCount = bufferFrameCount
    }

    public static let standard = Self()

    public func validate() throws {
        guard maximumFileOutputByteCount > 0, maximumInlineOutputByteCount > 0,
              maximumInputFrameCount > 0, maximumOutputFrameCount > 0,
              maximumDurationSeconds.isFinite, maximumDurationSeconds > 0,
              timeoutSeconds.isFinite, timeoutSeconds > 0, timeoutSeconds <= 86_400,
              (1...65_536).contains(bufferFrameCount) else {
            throw HanlinMediaAudioConversionRequest.invalid("invalid_trusted_limits")
        }
    }

    func maximumOutputBytes(for mode: HanlinMediaOutputMode) -> Int {
        mode == .inline ? min(maximumFileOutputByteCount, maximumInlineOutputByteCount)
            : maximumFileOutputByteCount
    }
}

public struct HanlinMediaAudioConversionRequest: Codable, Sendable {
    public var operation: HanlinMediaAudioConversionOperation
    public var inputBase64: [String]?
    /// Original shared PCM value type; every target coordinate is explicit.
    public var targetFormat: HanlinSoundPCMFormat
    public var container: HanlinMediaAudioContainer
    public var channelMap: [Int]?
    public var downmix: Bool?
    public var dither: Bool?
    public var quality: HanlinMediaAudioQuality?
    public var algorithm: HanlinMediaAudioAlgorithm?
    public var outputMode: HanlinMediaOutputMode?

    public init(operation: HanlinMediaAudioConversionOperation,
                targetFormat: HanlinSoundPCMFormat, container: HanlinMediaAudioContainer) {
        self.operation = operation; self.targetFormat = targetFormat; self.container = container
    }

    public var effectiveOutputMode: HanlinMediaOutputMode { outputMode ?? .file }

    public static func decode(_ json: String, externalInputCount: Int? = nil,
                              inputBudget: HanlinAppleMediaInputBudget = .standard) throws -> Self {
        try inputBudget.validate()
        if let externalInputCount, externalInputCount != 1 { throw invalid("exactly_one_input_required") }
        try inputBudget.validateWireByteCount(json.utf8.count, externalInputs: externalInputCount != nil)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinMediaAudioConversionOperation(rawValue: raw) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        if let format = object["targetFormat"] as? [String: Any] {
            try validateObject(format, keys: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        }
        let value = try JSONDecoder().decode(Self.self, from: data)
        try value.validate(externalInputCount: externalInputCount, inputBudget: inputBudget)
        return value
    }

    public func validate(externalInputCount: Int? = nil,
                         inputBudget: HanlinAppleMediaInputBudget = .standard) throws {
        try inputBudget.validate()
        guard (externalInputCount != nil) != (inputBase64 != nil),
              (externalInputCount ?? inputBase64?.count) == 1 else {
            throw Self.invalid("exactly_one_input_required")
        }
        try inputBudget.validateInputCount(1)
        try Self.validateFormat(targetFormat)
        if operation == .capabilities, outputMode != nil { throw Self.invalid("capabilities_disallow_output_mode") }
        if let channelMap {
            guard channelMap.count == targetFormat.channelCount,
                  channelMap.allSatisfy({ (-1...31).contains($0) }), downmix == nil else {
                throw Self.invalid("invalid_or_ambiguous_channel_map")
            }
        }
        // Bound the only unbounded typed source before JSONEncoder allocates.
        // All other strings are enums; channelMap is already at most 32 entries.
        let encodedCount = inputBase64?.first?.utf8.count ?? 0
        if inputBase64 != nil {
            let maximum = min(inputBudget.maximumInlineInputByteCount,
                min(inputBudget.maximumTotalInlineInputByteCount, inputBudget.maximumTotalSnapshotByteCount))
            guard encodedCount <= (try HanlinAppleMediaInputBudget.encodedByteCount(for: maximum)) else {
                throw HanlinMediaRequest.invalid("inline_input_byte_limit_exceeded")
            }
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        let encoded = try encoder.encode(self)
        try inputBudget.validateSerializedRequestByteCount(encoded.count, inlineEncodedByteCount: encodedCount)
        if let input = inputBase64?.first {
            let admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
            _ = try admission.inlineData(input)
        }
    }

    static func validateFormat(_ format: HanlinSoundPCMFormat) throws {
        guard format.sampleRate.isFinite, (8_000...384_000).contains(format.sampleRate),
              (1...32).contains(format.channelCount) else {
            throw invalid("format_outside_service_bounds")
        }
        try format.validate()
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        HanlinMediaRequest.invalid("audio_conversion_" + reason)
    }

    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys), !object.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unexpected_or_null_parameter")
        }
    }
}

/// Actual AVAudioFormat/ASBD values. A compressed source can have no PCM common
/// format; zero native ASBD fields remain zero. Layout data is Apple's settings
/// value when supplied, not an inferred speaker arrangement.
public struct HanlinMediaAudioFormatDescription: Codable, Sendable, Equatable {
    public var sampleRate: Double
    public var formatID: UInt32
    public var formatFlags: UInt32
    public var bytesPerPacket: UInt32
    public var framesPerPacket: UInt32
    public var bytesPerFrame: UInt32
    public var channelCount: UInt32
    public var bitsPerChannel: UInt32
    public var commonFormat: HanlinSoundPCMCommonFormat?
    public var interleaved: Bool
    public var channelLayoutTag: UInt32?
    public var channelLayoutChannelCount: UInt32?
    public var channelLayoutData: Data?
}

public struct HanlinMediaAudioConverterSettings: Codable, Sendable, Equatable {
    public var channelMap: [Int]
    public var downmix: Bool
    public var dither: Bool
    public var sampleRateConverterQuality: Int
    public var sampleRateConverterAlgorithm: String?
    public var primeMethod: Int
    public var leadingPrimeFrames: UInt32
    public var trailingPrimeFrames: UInt32
}

public struct HanlinMediaAudioConversionCapabilities: Codable, Sendable {
    public var requestedTarget: HanlinSoundPCMFormat
    public var requestedContainer: HanlinMediaAudioContainer
    public var sourceFrameCount: String
    public var sourceFileFormat: HanlinMediaAudioFormatDescription
    public var inputProcessingFormat: HanlinMediaAudioFormatDescription
    public var targetProcessingFormat: HanlinMediaAudioFormatDescription
    public var converterAvailable: Bool
    /// False for the read-only query. A converter initializer is not a file
    /// writer probe and cannot prove that a container accepts the chosen PCM.
    public var fileWriterVerified: Bool
    public var converterSettings: HanlinMediaAudioConverterSettings?
}

public struct HanlinMediaAudioConversionReceipt: Codable, Sendable {
    public var committed: Bool
    public var outputMode: HanlinMediaOutputMode
    public var fileType: String
    public var contentType: String
    public var fileExtension: String
    public var byteCount: String
    public var sha256: String
    public var inputFramesRead: String
    public var outputFramesWritten: String
    public var verifiedFileFrameCount: String
    public var duration: HanlinMediaTime
    public var fileFormat: HanlinMediaAudioFormatDescription
    public var processingFormat: HanlinMediaAudioFormatDescription
    public var data: Data?
}

public struct HanlinMediaAudioConversionResult: Codable, Sendable {
    public var operation: HanlinMediaAudioConversionOperation
    public var capabilities: HanlinMediaAudioConversionCapabilities
    public var receipt: HanlinMediaAudioConversionReceipt?
    public var warnings: [String]
}
