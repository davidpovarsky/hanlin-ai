import Foundation

public enum HanlinMediaOperation: String, Codable, CaseIterable, Sendable {
    case inspectAsset = "inspect_asset", readMetadata = "read_metadata", listTracks = "list_tracks"
    case exportCapabilities = "export_capabilities", extractFrames = "extract_frames"
    case exportAsset = "export_asset", extractAudio = "extract_audio", compose
    public var writesOutput: Bool { [.exportAsset, .extractAudio, .compose, .extractFrames].contains(self) }
    public var requestKeys: Set<String> {
        let input: Set<String> = ["operation", "inputBase64", "preciseTiming"]
        let filters: Set<String> = ["trackIDs", "mediaTypes"]
        let export: Set<String> = ["presetName", "fileType", "timeRange", "fileLengthLimitBytes",
            "optimizeForNetworkUse", "allowsParallelizedExport", "multiplePasses", "metadataPolicy",
            "metadata", "audioTimePitchAlgorithm", "audioTrackGroupHandling", "progressIntervalSeconds"]
        switch self {
        case .inspectAsset: return input
        case .readMetadata: return input.union(["metadataFormats", "metadataIdentifiers", "preferredLanguages", "includeBinaryMetadata"])
        case .listTracks: return input.union(filters)
        case .exportCapabilities: return input.union(export).union(["includeEstimates"])
        case .extractFrames: return input.union(["outputMode", "times", "toleranceBefore", "toleranceAfter", "maximumSize",
            "applyPreferredTransform", "apertureMode", "dynamicRangePolicy", "imageEncoding", "imageQuality"])
        case .exportAsset: return input.union(export).union(["outputMode"])
        case .extractAudio: return input.union(export).union(filters).union(["outputMode"])
        case .compose: return input.union(export).union(["outputMode", "clips", "renderSize", "frameDuration"])
        }
    }
}
public enum HanlinMediaOutputMode: String, Codable, Sendable { case file, inline }
public enum HanlinMediaMetadataPolicy: String, Codable, Sendable { case preserve, removeAll, removeUserData, replace, merge }
public enum HanlinMediaImageEncoding: String, Codable, CaseIterable, Sendable { case png, jpeg, heic }
public enum HanlinMediaAperture: String, Codable, Sendable { case cleanAperture, productionAperture, encodedPixels }
public enum HanlinMediaDynamicRange: String, Codable, Sendable { case forceSDR, matchSource }
public enum HanlinMediaAudioTimePitch: String, Codable, Sendable { case spectral, timeDomain, varispeed }
public enum HanlinMediaAudioTrackGroupHandling: String, Codable, Sendable { case defaultHandling, preserveAlternateTracks }

/// Specify either seconds or an exact rational CMTime coordinate. Int64 values
/// stay strings in JSON; a frame at 1001/30000 seconds is never rounded by JS.
public struct HanlinMediaTimeInput: Codable, Sendable, Equatable {
    public var seconds: Double?
    public var value: String?
    public var timescale: Int32?
    public init(seconds: Double) { self.seconds = seconds }
    public init(value: Int64, timescale: Int32) { self.value = String(value); self.timescale = timescale }
    public var approximateSeconds: Double? {
        if let seconds { return seconds }
        guard let value, let number = Int64(value), let timescale, timescale > 0 else { return nil }
        return Double(number) / Double(timescale)
    }
    public func validate(nonnegative: Bool = false, positive: Bool = false) throws {
        let valid: Bool
        if let seconds { valid = seconds.isFinite && value == nil && timescale == nil }
        else if let value, let integer = Int64(value), let timescale {
            valid = String(integer) == value && timescale > 0
        } else { valid = false }
        guard valid, let value = approximateSeconds, value.isFinite,
              !nonnegative || value >= 0, !positive || value > 0 else { throw HanlinMediaRequest.invalid("invalid_time") }
    }
}
public struct HanlinMediaTimeRangeInput: Codable, Sendable, Equatable {
    public var start: HanlinMediaTimeInput
    public var duration: HanlinMediaTimeInput
    public init(start: HanlinMediaTimeInput, duration: HanlinMediaTimeInput) { self.start = start; self.duration = duration }
    public func validate() throws { try start.validate(nonnegative: true); try duration.validate(positive: true) }
}
public struct HanlinMediaSize: Codable, Sendable, Equatable {
    public var width: Double; public var height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    public func validate() throws {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { throw HanlinMediaRequest.invalid("invalid_size") }
    }
}
public struct HanlinMediaTransform: Codable, Sendable, Equatable {
    public var a: Double; public var b: Double; public var c: Double
    public var d: Double; public var tx: Double; public var ty: Double
    public init(a: Double = 1, b: Double = 0, c: Double = 0, d: Double = 1, tx: Double = 0, ty: Double = 0) {
        self.a = a; self.b = b; self.c = c; self.d = d; self.tx = tx; self.ty = ty
    }
    public func validate() throws {
        guard [a,b,c,d,tx,ty].allSatisfy(\.isFinite) else { throw HanlinMediaRequest.invalid("invalid_transform") }
    }
}
public struct HanlinMediaCompositionClip: Codable, Sendable {
    public var inputIndex: Int
    public var sourceRange: HanlinMediaTimeRangeInput?
    public var targetStart: HanlinMediaTimeInput?
    public var targetDuration: HanlinMediaTimeInput?
    public var trackIDs: [Int32]?
    public var mediaTypes: [String]?
    public var volume: Float?
    public var transform: HanlinMediaTransform?
    public init(inputIndex: Int) { self.inputIndex = inputIndex }
    public func validate(inputCount: Int?) throws {
        guard inputIndex >= 0, inputCount.map({ inputIndex < $0 }) ?? true else { throw HanlinMediaRequest.invalid("invalid_input_index") }
        try sourceRange?.validate(); try targetStart?.validate(nonnegative: true); try targetDuration?.validate(positive: true)
        try transform?.validate()
        if let volume, !volume.isFinite || !(0...1).contains(volume) { throw HanlinMediaRequest.invalid("native_volume_range_required") }
        if let trackIDs, Set(trackIDs).count != trackIDs.count { throw HanlinMediaRequest.invalid("duplicate_track_id") }
        if let mediaTypes, mediaTypes.contains(where: \.isEmpty) { throw HanlinMediaRequest.invalid("empty_media_type") }
    }
}
public struct HanlinMediaMetadataInput: Codable, Sendable {
    public var identifier: String
    public var stringValue: String?
    public var numberValue: Double?
    public var dateValue: String?
    public var dataBase64: String?
    public var extendedLanguageTag: String?
    public var localeIdentifier: String?
    public var dataType: String?
    public init(identifier: String, stringValue: String) { self.identifier = identifier; self.stringValue = stringValue }
    public func validate() throws {
        let pieces = identifier.split(separator: "/", omittingEmptySubsequences: false)
        guard pieces.count == 2, pieces.allSatisfy({ !$0.isEmpty }),
              [stringValue != nil, numberValue != nil, dateValue != nil, dataBase64 != nil].filter({ $0 }).count == 1 else {
            throw HanlinMediaRequest.invalid("metadata_requires_exactly_one_typed_value")
        }
        if let numberValue, !numberValue.isFinite { throw HanlinMediaRequest.invalid("nonfinite_metadata_number") }
        if let dateValue, Self.parseDate(dateValue) == nil { throw HanlinMediaRequest.invalid("invalid_metadata_date") }
        if let dataBase64, Data(base64Encoded: dataBase64) == nil { throw HanlinMediaRequest.invalid("invalid_metadata_data") }
    }
    static func parseDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }
}

public struct HanlinMediaRequest: Codable, Sendable {
    public var operation: HanlinMediaOperation
    public var inputBase64: [String]?
    public var preciseTiming: Bool?
    public var trackIDs: [Int32]?
    public var mediaTypes: [String]?
    public var metadataFormats: [String]?
    public var metadataIdentifiers: [String]?
    public var preferredLanguages: [String]?
    public var includeBinaryMetadata: Bool?
    public var presetName: String?
    public var fileType: String?
    public var timeRange: HanlinMediaTimeRangeInput?
    public var fileLengthLimitBytes: String?
    public var optimizeForNetworkUse: Bool?
    public var allowsParallelizedExport: Bool?
    public var multiplePasses: Bool?
    public var metadataPolicy: HanlinMediaMetadataPolicy?
    public var metadata: [HanlinMediaMetadataInput]?
    public var audioTimePitchAlgorithm: HanlinMediaAudioTimePitch?
    public var audioTrackGroupHandling: HanlinMediaAudioTrackGroupHandling?
    public var progressIntervalSeconds: Double?
    public var includeEstimates: Bool?
    public var outputMode: HanlinMediaOutputMode?
    public var times: [HanlinMediaTimeInput]?
    public var toleranceBefore: HanlinMediaTimeInput?
    public var toleranceAfter: HanlinMediaTimeInput?
    public var maximumSize: HanlinMediaSize?
    public var applyPreferredTransform: Bool?
    public var apertureMode: HanlinMediaAperture?
    public var dynamicRangePolicy: HanlinMediaDynamicRange?
    public var imageEncoding: HanlinMediaImageEncoding?
    public var imageQuality: Double?
    public var clips: [HanlinMediaCompositionClip]?
    public var renderSize: HanlinMediaSize?
    public var frameDuration: HanlinMediaTimeInput?
    public init(operation: HanlinMediaOperation) { self.operation = operation }
    public var effectiveOutputMode: HanlinMediaOutputMode { outputMode ?? .file }

    public static func decode(_ json: String, externalInputCount: Int? = nil) throws -> Self {
        try decode(json, externalInputCount: externalInputCount, inputBudget: .standard)
    }

    /// The policy comes from trusted Swift Host code, never from request JSON.
    public static func decode(_ json: String, externalInputCount: Int? = nil,
                              inputBudget: HanlinAppleMediaInputBudget) throws -> Self {
        try inputBudget.validate()
        if let externalInputCount { try inputBudget.validateInputCount(externalInputCount) }
        try inputBudget.validateWireByteCount(json.utf8.count, externalInputs: externalInputCount != nil)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinMediaOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        try validateObject(object, keys: operation.requestKeys)
        let timeKeys: Set<String> = ["seconds", "value", "timescale"]
        func time(_ value: Any?) throws {
            if let value = value as? [String: Any] { try validateObject(value, keys: timeKeys) }
        }
        func range(_ value: Any?) throws {
            if let value = value as? [String: Any] {
                try validateObject(value, keys: ["start", "duration"]); try time(value["start"]); try time(value["duration"])
            }
        }
        for key in ["toleranceBefore", "toleranceAfter", "frameDuration"] { try time(object[key]) }
        for value in object["times"] as? [Any] ?? [] { try time(value) }
        try range(object["timeRange"])
        for key in ["maximumSize", "renderSize"] {
            if let value = object[key] as? [String: Any] { try validateObject(value, keys: ["width", "height"]) }
        }
        for value in object["clips"] as? [[String: Any]] ?? [] {
            try validateObject(value, keys: ["inputIndex", "sourceRange", "targetStart", "targetDuration", "trackIDs", "mediaTypes", "volume", "transform"])
            try range(value["sourceRange"]); try time(value["targetStart"]); try time(value["targetDuration"])
            if let transform = value["transform"] as? [String: Any] { try validateObject(transform, keys: ["a", "b", "c", "d", "tx", "ty"]) }
        }
        for value in object["metadata"] as? [[String: Any]] ?? [] {
            try validateObject(value, keys: ["identifier", "stringValue", "numberValue", "dateValue", "dataBase64",
                "extendedLanguageTag", "localeIdentifier", "dataType"])
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalInputCount: externalInputCount, inputBudget: inputBudget)
        return request
    }
    public func validate(externalInputCount: Int? = nil) throws {
        try validate(externalInputCount: externalInputCount, inputBudget: .standard)
    }

    public func validate(externalInputCount: Int? = nil,
                         inputBudget: HanlinAppleMediaInputBudget) throws {
        try inputBudget.validate()
        if let externalInputCount { try inputBudget.validateInputCount(externalInputCount) }
        guard (externalInputCount != nil) != (inputBase64 != nil) else {
            throw Self.invalid("exactly_one_authorized_input_set_required")
        }
        let inlineEncodedByteCount = try inputBudget.validateSourceValues(self)
        let encoder = JSONEncoder()
        // This encoding only validates the original typed request. Keeping Base64
        // slashes unescaped lets actual option/structure bytes be counted apart.
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let encodedData = try encoder.encode(self)
        try inputBudget.validateSerializedRequestByteCount(encodedData.count,
            inlineEncodedByteCount: inlineEncodedByteCount)
        let encoded = try JSONSerialization.jsonObject(with: encodedData) as? [String: Any] ?? [:]
        guard Set(encoded.keys).isSubset(of: operation.requestKeys) else { throw Self.invalid("unexpected_operation_parameter") }
        let count: Int
        if let externalInputCount { count = externalInputCount }
        else {
            let values = inputBase64!
            var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
            for value in values { try admission.decodeInline(value) }
            count = values.count
        }
        try inputBudget.validateInputCount(count)
        guard count > 0, operation == .compose || count == 1 else { throw Self.invalid("invalid_input_count") }
        for value in [presetName, fileType].compactMap({ $0 }) where value.isEmpty { throw Self.invalid("empty_native_export_option") }
        if let fileLengthLimitBytes {
            guard let value = Int64(fileLengthLimitBytes), value >= 0, String(value) == fileLengthLimitBytes else {
                throw Self.invalid("invalid_native_file_length_limit")
            }
        }
        if let progressIntervalSeconds, !progressIntervalSeconds.isFinite || progressIntervalSeconds <= 0 {
            throw Self.invalid("invalid_progress_interval")
        }
        if let imageQuality, !imageQuality.isFinite || !(0...1).contains(imageQuality) { throw Self.invalid("invalid_image_quality") }
        if let trackIDs, Set(trackIDs).count != trackIDs.count { throw Self.invalid("duplicate_track_id") }
        for values in [mediaTypes, metadataFormats, metadataIdentifiers, preferredLanguages].compactMap({ $0 }) {
            guard !values.contains(where: \.isEmpty) else { throw Self.invalid("empty_filter_value") }
        }
        try timeRange?.validate(); try maximumSize?.validate(); try renderSize?.validate()
        try frameDuration?.validate(positive: true)
        try toleranceBefore?.validate(nonnegative: true); try toleranceAfter?.validate(nonnegative: true)
        for value in metadata ?? [] { try value.validate() }
        let policy = metadataPolicy ?? .preserve
        if [.replace, .merge].contains(policy) {
            guard metadata != nil else { throw Self.invalid("metadata_values_required") }
        } else if metadata != nil { throw Self.invalid("metadata_values_require_replace_or_merge") }
        if operation == .extractFrames {
            if imageQuality != nil && (imageEncoding ?? .png) == .png { throw Self.invalid("png_has_no_lossy_quality_parameter") }
            guard let times, !times.isEmpty else { throw Self.invalid("frame_times_required") }
            for value in times { try value.validate(nonnegative: true) }
        }
        if operation == .compose {
            guard let clips, !clips.isEmpty else { throw Self.invalid("composition_clips_required") }
            for clip in clips { try clip.validate(inputCount: count) }
            if audioTrackGroupHandling == .preserveAlternateTracks && clips.contains(where: { $0.volume != nil }) {
                throw Self.invalid("native_alternate_audio_handling_conflicts_with_mix")
            }
        }
    }
    static func invalid(_ message: String) -> HanlinAppleDeviceServiceError { .invalidRequest("media_" + message) }
    private static func validateObject(_ value: [String: Any], keys: Set<String>) throws {
        guard Set(value.keys).isSubset(of: keys), !value.values.contains(where: { $0 is NSNull }) else {
            throw invalid("unexpected_or_null_parameter")
        }
    }
}

public struct HanlinMediaTime: Codable, Sendable, Equatable {
    public var value: String; public var timescale: Int32; public var epoch: String; public var flags: UInt32
    public var kind: String; public var seconds: Double?
}
public struct HanlinMediaTimeRange: Codable, Sendable, Equatable { public var start: HanlinMediaTime; public var duration: HanlinMediaTime }
public struct HanlinMediaFailure: Codable, Sendable {
    public var domain: String; public var code: Int; public var description: String
}
public struct HanlinMediaAssetInfo: Codable, Sendable {
    public var duration: HanlinMediaTime
    public var playable: Bool; public var readable: Bool; public var exportable: Bool; public var composable: Bool
    public var hasProtectedContent: Bool; public var providesPreciseDurationAndTiming: Bool
    public var preferredRate: Float; public var preferredVolume: Float; public var preferredTransform: HanlinMediaTransform
    public var metadataFormats: [String]; public var trackCount: Int; public var trackGroups: [[Int32]]
}
public struct HanlinMediaFormatDescription: Codable, Sendable {
    public var mediaType: String; public var mediaSubType: String
    public var audioSampleRate: Double?; public var audioChannels: UInt32?; public var audioBitsPerChannel: UInt32?
    public var audioBytesPerFrame: UInt32?; public var audioFormatFlags: UInt32?
    public var videoWidth: Int32?; public var videoHeight: Int32?
    public var extensionsJSON: String?; public var extensionsDescription: String?
}
public struct HanlinMediaTrack: Codable, Sendable {
    public var id: Int32; public var mediaType: String; public var timeRange: HanlinMediaTimeRange
    public var enabled: Bool; public var playable: Bool; public var decodable: Bool; public var selfContained: Bool
    public var totalSampleDataLength: String; public var naturalTimeScale: Int32; public var estimatedDataRate: Float
    public var languageCode: String?; public var extendedLanguageTag: String?
    public var naturalSize: HanlinMediaSize?; public var preferredTransform: HanlinMediaTransform?
    public var nominalFrameRate: Float?; public var minFrameDuration: HanlinMediaTime?
    public var preferredVolume: Float?; public var formats: [HanlinMediaFormatDescription]
}
public struct HanlinMediaMetadata: Codable, Sendable {
    public var format: String?; public var identifier: String?; public var commonKey: String?
    public var keySpace: String?; public var keyDescription: String?; public var dataType: String?
    public var localeIdentifier: String?; public var extendedLanguageTag: String?
    public var time: HanlinMediaTime; public var duration: HanlinMediaTime
    public var stringValue: String?; public var numberString: String?; public var numberObjCType: String?
    public var dateValue: String?; public var dataBase64: String?; public var binaryByteCount: String?
    public var valueDescription: String?
}
public struct HanlinMediaExportCapability: Codable, Sendable {
    public var presetName: String; public var fileTypes: [String]
    public var estimatedOutputFileLengthBytes: String?; public var estimatedMaximumDuration: HanlinMediaTime?
    public var estimateFailure: HanlinMediaFailure?
}
public struct HanlinMediaFrame: Codable, Sendable {
    public var requestIndex: Int; public var requestedTime: HanlinMediaTime; public var actualTime: HanlinMediaTime?
    public var outputMode: HanlinMediaOutputMode; public var committed: Bool = false
    public var byteCount: String?; public var sha256: String?; public var fileExtension: String?
    public var contentType: String?; public var width: Int?; public var height: Int?; public var bitsPerComponent: Int?
    public var data: Data?; public var failure: HanlinMediaFailure?
}
public struct HanlinMediaExportReceipt: Codable, Sendable {
    public var committed: Bool; public var outputMode: HanlinMediaOutputMode
    public var fileType: String; public var contentType: String; public var fileExtension: String?
    public var byteCount: String; public var sha256: String; public var presetName: String
    public var duration: HanlinMediaTime; public var data: Data?
}
public struct HanlinMediaProgress: Codable, Sendable {
    public var stage: String; public var completedUnitCount: Int?; public var totalUnitCount: Int?
    public var fractionCompleted: Double?; public var frame: HanlinMediaFrame?
    public init(stage: String, completedUnitCount: Int? = nil, totalUnitCount: Int? = nil,
                fractionCompleted: Double? = nil, frame: HanlinMediaFrame? = nil) {
        self.stage = stage; self.completedUnitCount = completedUnitCount; self.totalUnitCount = totalUnitCount
        self.fractionCompleted = fractionCompleted; self.frame = frame
    }
}
public struct HanlinMediaResult: Codable, Sendable {
    public var operation: HanlinMediaOperation
    public var completionStatus: String = "completed"
    public var cancelled: Bool = false; public var requestedFrameCount: Int?
    public var asset: HanlinMediaAssetInfo?
    public var metadata: [HanlinMediaMetadata] = []
    public var tracks: [HanlinMediaTrack] = []
    public var exportCapabilities: [HanlinMediaExportCapability] = []
    public var frames: [HanlinMediaFrame] = []
    public var export: HanlinMediaExportReceipt?
    public var warnings: [String] = []
    public init(operation: HanlinMediaOperation) { self.operation = operation }
}
public enum HanlinAppleMediaError: Error, LocalizedError, Sendable {
    case frameworkUnavailable, nativeTimeUnavailable, nativeExportUnavailable, nativeImageEncodingUnavailable
    case sourceProtected, nativeTrackUnavailable, nativeCompositionUnavailable
    case outputDestinationRequired, outputAlreadyExists, invalidOutputDestination
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "media_framework_unavailable"
        case .nativeTimeUnavailable: "media_time_not_representable_by_native_api"
        case .nativeExportUnavailable: "media_native_export_unavailable"
        case .nativeImageEncodingUnavailable: "media_native_image_encoding_unavailable"
        case .sourceProtected: "media_source_protected"
        case .nativeTrackUnavailable: "media_native_track_unavailable"
        case .nativeCompositionUnavailable: "media_native_composition_unavailable"
        case .outputDestinationRequired: "media_new_authorized_output_destination_required"
        case .outputAlreadyExists: "media_output_destination_already_exists"
        case .invalidOutputDestination: "media_output_requires_new_authorized_file_url"
        }
    }
}
